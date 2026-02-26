;; ============================================================
;; Pylon - On-chain Contract Registry & Event Index
;; A decentralized indexer registry on the Stacks blockchain
;; ============================================================

;; -------------------------------------------------------
;; Constants
;; -------------------------------------------------------
(define-constant PYLON-OWNER tx-sender)
(define-constant ERR-NOT-OWNER (err u100))
(define-constant ERR-ALREADY-REGISTERED (err u101))
(define-constant ERR-NOT-FOUND (err u102))
(define-constant ERR-INVALID-INPUT (err u103))
(define-constant ERR-NOT-AUTHORIZED (err u104))
(define-constant ERR-PAUSED (err u105))

;; -------------------------------------------------------
;; Data Variables
;; -------------------------------------------------------

;; Tracks total number of registered contracts
(define-data-var pylon-total-contracts uint u0)

;; Tracks total number of indexed events
(define-data-var pylon-total-events uint u0)

;; Pause switch for emergency stop
(define-data-var pylon-is-paused bool false)

;; -------------------------------------------------------
;; Data Maps
;; -------------------------------------------------------

;; Registry of indexed contracts
;; key: contract principal
;; value: metadata about the contract
(define-map pylon-contract-registry
  principal
  {
    owner: principal,
    name: (string-ascii 64),
    description: (string-ascii 256),
    abi-hash: (buff 32),        ;; SHA256 hash of the contract ABI
    registered-at: uint,        ;; block height
    active: bool,
    signal-count: uint
  }
)

;; Index of events emitted by registered contracts
;; key: { contract, signal-id }
(define-map pylon-signal-index
  { contract: principal, signal-id: uint }
  {
    signal-name: (string-ascii 64),
    block-height: uint,
    tx-sender: principal,
    payload-hash: (buff 32)     ;; hash of the serialized event payload
  }
)

;; Tracks the next signal ID per contract
(define-map pylon-signal-nonce principal uint)

;; Authorized pylon relay nodes that can write events
(define-map pylon-authorized-relays principal bool)

;; -------------------------------------------------------
;; Private Helpers
;; -------------------------------------------------------

(define-private (is-pylon-owner)
  (is-eq tx-sender PYLON-OWNER)
)

(define-private (is-pylon-relay)
  (default-to false (map-get? pylon-authorized-relays tx-sender))
)

(define-private (get-next-signal-id (contract principal))
  (let ((current (default-to u0 (map-get? pylon-signal-nonce contract))))
    (begin
      (map-set pylon-signal-nonce contract (+ current u1))
      current
    )
  )
)

;; -------------------------------------------------------
;; Admin Functions
;; -------------------------------------------------------

;; Pause / unpause the contract
(define-public (pylon-set-paused (paused bool))
  (begin
    (asserts! (is-pylon-owner) ERR-NOT-OWNER)
    (var-set pylon-is-paused paused)
    (ok paused)
  )
)

;; Add an authorized pylon relay node
(define-public (pylon-authorize-relay (relay principal))
  (begin
    (asserts! (is-pylon-owner) ERR-NOT-OWNER)
    (map-set pylon-authorized-relays relay true)
    (ok true)
  )
)

;; Remove an authorized pylon relay node
(define-public (pylon-revoke-relay (relay principal))
  (begin
    (asserts! (is-pylon-owner) ERR-NOT-OWNER)
    (map-delete pylon-authorized-relays relay)
    (ok true)
  )
)

;; -------------------------------------------------------
;; Contract Registry Functions
;; -------------------------------------------------------

;; Register a contract for indexing
(define-public (pylon-register-contract
    (contract principal)
    (name (string-ascii 64))
    (description (string-ascii 256))
    (abi-hash (buff 32))
  )
  (begin
    (asserts! (not (var-get pylon-is-paused)) ERR-PAUSED)
    (asserts! (is-none (map-get? pylon-contract-registry contract)) ERR-ALREADY-REGISTERED)
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)

    (map-set pylon-contract-registry contract {
      owner: tx-sender,
      name: name,
      description: description,
      abi-hash: abi-hash,
      registered-at: stacks-block-height,
      active: true,
      signal-count: u0
    })

    (var-set pylon-total-contracts (+ (var-get pylon-total-contracts) u1))
    (print { event: "pylon-contract-registered", contract: contract, owner: tx-sender, block: stacks-block-height })
    (ok true)
  )
)

;; Update contract metadata (owner only)
(define-public (pylon-update-contract
    (contract principal)
    (description (string-ascii 256))
    (abi-hash (buff 32))
  )
  (let ((entry (unwrap! (map-get? pylon-contract-registry contract) ERR-NOT-FOUND)))
    (begin
      (asserts! (not (var-get pylon-is-paused)) ERR-PAUSED)
      (asserts! (is-eq tx-sender (get owner entry)) ERR-NOT-AUTHORIZED)

      (map-set pylon-contract-registry contract (merge entry {
        description: description,
        abi-hash: abi-hash
      }))

      (print { event: "pylon-contract-updated", contract: contract, block: stacks-block-height })
      (ok true)
    )
  )
)

;; Deactivate a contract from indexing
(define-public (pylon-deactivate-contract (contract principal))
  (let ((entry (unwrap! (map-get? pylon-contract-registry contract) ERR-NOT-FOUND)))
    (begin
      (asserts! (or (is-pylon-owner) (is-eq tx-sender (get owner entry))) ERR-NOT-AUTHORIZED)
      (map-set pylon-contract-registry contract (merge entry { active: false }))
      (print { event: "pylon-contract-deactivated", contract: contract, block: stacks-block-height })
      (ok true)
    )
  )
)

;; -------------------------------------------------------
;; Signal Indexing Functions
;; -------------------------------------------------------

;; Index a new signal event for a registered contract
;; Called by authorized pylon relay nodes off-chain
(define-public (pylon-index-signal
    (contract principal)
    (signal-name (string-ascii 64))
    (payload-hash (buff 32))
  )
  (let (
    (entry (unwrap! (map-get? pylon-contract-registry contract) ERR-NOT-FOUND))
    (signal-id (get-next-signal-id contract))
  )
    (begin
      (asserts! (not (var-get pylon-is-paused)) ERR-PAUSED)
      (asserts! (is-pylon-relay) ERR-NOT-AUTHORIZED)
      (asserts! (get active entry) ERR-NOT-FOUND)
      (asserts! (> (len signal-name) u0) ERR-INVALID-INPUT)

      (map-set pylon-signal-index
        { contract: contract, signal-id: signal-id }
        {
          signal-name: signal-name,
          block-height: stacks-block-height,
          tx-sender: tx-sender,
          payload-hash: payload-hash
        }
      )

      ;; Update signal count on registry entry
      (map-set pylon-contract-registry contract (merge entry {
        signal-count: (+ (get signal-count entry) u1)
      }))

      (var-set pylon-total-events (+ (var-get pylon-total-events) u1))
      (print {
        event: "pylon-signal-indexed",
        contract: contract,
        signal-id: signal-id,
        signal-name: signal-name,
        block: stacks-block-height
      })
      (ok signal-id)
    )
  )
)

;; -------------------------------------------------------
;; Read-Only Functions
;; -------------------------------------------------------

;; Get contract registry entry
(define-read-only (pylon-get-contract (contract principal))
  (map-get? pylon-contract-registry contract)
)

;; Get a specific indexed signal
(define-read-only (pylon-get-signal (contract principal) (signal-id uint))
  (map-get? pylon-signal-index { contract: contract, signal-id: signal-id })
)

;; Get total registered contracts
(define-read-only (pylon-get-total-contracts)
  (var-get pylon-total-contracts)
)

;; Get total indexed events
(define-read-only (pylon-get-total-events)
  (var-get pylon-total-events)
)

;; Get the current signal nonce for a contract
(define-read-only (pylon-get-signal-nonce (contract principal))
  (default-to u0 (map-get? pylon-signal-nonce contract))
)

;; Check if an address is an authorized pylon relay
(define-read-only (pylon-is-authorized-relay (relay principal))
  (default-to false (map-get? pylon-authorized-relays relay))
)

;; Check if pylon is paused
(define-read-only (pylon-get-paused)
  (var-get pylon-is-paused)
)

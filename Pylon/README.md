# Pylon

**A decentralized contract registry and signal indexer for the Stacks blockchain.**

Pylon is an open, on-chain alternative to subgraph-style indexers. It allows developers to register their Clarity smart contracts, track on-chain signals, and query indexed data - all anchored to Bitcoin through Stacks.

---

## Why Pylon?

Existing subgraph solutions (like The Graph) are EVM-centric and require off-chain infrastructure with centralized trust assumptions. Pylon brings the registry and signal accountability layer **on-chain** using Clarity, giving you:

- **Verifiable indexing** - Signal records are stored on-chain with payload hashes, making tampering detectable
- **Bitcoin finality** - All indexed data is secured by Bitcoin's PoW through Stacks
- **Permissioned relays** - Only authorized pylon relay nodes can write signals, preventing spam
- **Predictable contracts** - Clarity's decidability means no reentrancy bugs or hidden surprises

---

## Architecture

```
Off-chain Pylon Relay Node (Chainhook-based)
        |
        |  watches contract signals
        v
  pylon.clar  <---- Developer registers contract
        |
        |  stores signal hashes + metadata
        v
   Stacks Chain (anchored to Bitcoin)
```

### Core Components

| Component | Description |
|---|---|
| `pylon-contract-registry` | Map of registered contracts with owner, ABI hash, and metadata |
| `pylon-signal-index` | Map of indexed signals keyed by `{contract, signal-id}` |
| `pylon-authorized-relays` | Whitelist of relay nodes permitted to write signals |
| Admin functions | Pause switch, relay management |

---

## Smart Contract

The core contract is written in **Clarity** and lives at `pylon.clar`.

### Key Functions

#### Registry
```clarity
;; Register your contract for indexing
(pylon-register-contract contract name description abi-hash)

;; Update metadata
(pylon-update-contract contract description abi-hash)

;; Deactivate a contract
(pylon-deactivate-contract contract)
```

#### Signal Indexing
```clarity
;; Index a signal (authorized relay nodes only)
(pylon-index-signal contract signal-name payload-hash)
```

#### Read-Only Queries
```clarity
;; Look up a contract
(pylon-get-contract contract)

;; Get a specific signal
(pylon-get-signal contract signal-id)

;; Global stats
(pylon-get-total-contracts)
(pylon-get-total-events)
```

---

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development toolchain
- [Stacks Wallet](https://wallet.hiro.so/) - for testnet deployment

### Installation

```bash
git clone https://github.com/OzyyVI/pylon
cd pylon
clarinet check        # validate contract syntax
clarinet test         # run test suite
```

### Deploy to Testnet

```bash
clarinet deployments apply --testnet
```

### Deploy to Mainnet

```bash
clarinet deployments apply --mainnet
```

---

## Usage Example

**1. Register your contract:**
```clarity
(contract-call? .pylon pylon-register-contract
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM.my-defi-contract
  "My DeFi Protocol"
  "Lending and borrowing protocol on Stacks"
  0x...abihash...
)
```

**2. Run a pylon relay node** (using Chainhook):
```bash
chainhook predicates apply pylon-predicate.json --testnet
```

**3. Query indexed signals:**
```clarity
(contract-call? .pylon pylon-get-signal
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM.my-defi-contract
  u0
)
```

---

## Roadmap

- [ ] Core registry contract (complete)
- [ ] Chainhook-based relay node (off-chain)
- [ ] GraphQL query API layer
- [ ] Web dashboard for browsing indexed contracts
- [ ] Token-gated relay staking / slashing
- [ ] Multi-contract batch registration

---

## Contributing

Pull requests are welcome! Please open an issue first to discuss major changes.

---

## License

MIT - Pylon Contributors
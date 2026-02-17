# StandardDAO

A technical standards adoption protocol built on the Stacks blockchain. StandardDAO implements stake-weighted consensus for ratifying technical specifications, enabling decentralized communities to formally adopt standards through a transparent, on-chain governance process.

---

## Table of Contents

- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

---

## Features

- **Stake-Weighted Voting**: Voting power is directly proportional to the amount of STX staked by each member. Members with greater stake carry proportionally more influence over ratification outcomes.
- **Specification Lifecycle Management**: Technical specifications move through a defined lifecycle: Draft, Voting, Ratified, Rejected, or Withdrawn. Each transition is controlled and recorded on-chain.
- **Configurable Governance Parameters**: The contract owner can adjust the voting period length, quorum percentage, and approval threshold to suit the community's evolving needs.
- **Quorum Enforcement**: A ratification attempt fails if the total participating stake weight does not meet the configured quorum percentage of the total staked weight snapshotted at voting open.
- **Approval Threshold Enforcement**: Among participating voters, a configurable supermajority of stake weight must approve for a specification to be ratified.
- **Immutable Vote Records**: Each vote cast is permanently recorded on-chain. Double-voting is prevented at the contract level.
- **Proposer and Owner Controls**: Only a specification's proposer or the contract owner may open voting or withdraw a draft specification.
- **Total Weight Snapshot**: When voting opens, the total staked weight is snapshotted to provide a stable denominator for quorum calculations, preventing manipulation through late staking.
- **Outcome Preview**: A read-only function allows anyone to preview the projected ratification outcome for any specification without finalizing state.
- **Permissionless Finalization**: Any principal may call `finalize-spec` after a voting period ends, ensuring ratification is not gated on the proposer or owner.

---

## Technical Specifications

| Property              | Value                                              |
|-----------------------|----------------------------------------------------|
| Blockchain            | Stacks                                             |
| Language              | Clarity 3                                          |
| Epoch                 | Latest                                             |
| Contract Name         | StandardDAO                                        |
| Minimum Stake         | 1,000,000 micro-STX (1 STX)                        |
| Default Voting Period | 1,440 blocks (~10 days at 144 blocks/day)          |
| Default Quorum        | 30% of total staked weight must participate        |
| Default Approval      | 66% of participating stake weight must approve     |
| Spec Title Max Length | 64 characters (ASCII)                              |
| Spec Description Max  | 512 characters (UTF-8)                             |

### Status Codes

| Code | Constant          | Meaning                                      |
|------|-------------------|----------------------------------------------|
| 0    | STATUS-DRAFT      | Submitted, awaiting voting to open           |
| 1    | STATUS-VOTING     | Voting period is active                      |
| 2    | STATUS-RATIFIED   | Quorum and approval threshold both met       |
| 3    | STATUS-REJECTED   | Quorum was not met or threshold was not met  |
| 4    | STATUS-WITHDRAWN  | Withdrawn by proposer before voting opened   |

### Error Codes

| Code | Constant                | Cause                                                   |
|------|-------------------------|---------------------------------------------------------|
| 100  | ERR-NOT-OWNER           | Caller is not the contract owner                        |
| 101  | ERR-NOT-MEMBER          | Caller has no active stake                              |
| 102  | ERR-ALREADY-MEMBER      | Reserved                                                |
| 103  | ERR-SPEC-NOT-FOUND      | No specification exists with the given ID               |
| 104  | ERR-ALREADY-VOTED       | Caller has already cast a vote on this specification    |
| 105  | ERR-VOTING-CLOSED       | Voting is not currently open for this specification     |
| 106  | ERR-VOTING-OPEN         | Operation requires voting to not yet be open            |
| 107  | ERR-INSUFFICIENT-STAKE  | Amount is below minimum or exceeds staked balance       |
| 108  | ERR-ZERO-AMOUNT         | Amount must be greater than zero                        |
| 109  | ERR-ALREADY-RATIFIED    | Reserved                                                |
| 110  | ERR-ALREADY-REJECTED    | Reserved                                                |
| 111  | ERR-INVALID-TITLE       | Title is empty                                          |
| 112  | ERR-INVALID-QUORUM      | Quorum percentage is out of range (1-100)               |
| 113  | ERR-INVALID-THRESHOLD   | Approval percentage is out of range (1-100)             |
| 114  | ERR-TRANSFER-FAILED     | STX transfer failed                                     |
| 115  | ERR-SPEC-WITHDRAWN      | Reserved                                                |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.x or later
- [Node.js](https://nodejs.org/) v18 or later (for running tests)
- [npm](https://www.npmjs.com/) or compatible package manager

### Setup

1. Clone the repository:

```bash
git clone <repository-url>
cd StandardDAO
```

2. Navigate to the contract directory and install dependencies:

```bash
cd StandardDAO_contract
npm install
```

3. Verify the Clarinet project is configured correctly:

```bash
clarinet check
```

This runs the static analyzer on `contracts/StandardDAO.clar` and confirms the contract compiles without errors.

---

## Usage Examples

### Using the Clarinet Console

Start the Clarinet REPL to interact with the contract in a local simulated environment:

```bash
cd StandardDAO_contract
clarinet console
```

#### Stake STX to become a member

```clarity
;; Stake 5 STX (5,000,000 micro-STX) as wallet_1
(contract-call? .StandardDAO stake u5000000)
```

#### Submit a technical specification

```clarity
;; Must be a member to submit
(contract-call? .StandardDAO submit-spec
  "RFC-001: Data Encoding Standard"
  u"Defines a canonical binary encoding format for structured protocol messages, including field ordering, type tags, and length-prefix conventions.")
;; Returns (ok u1) where u1 is the new spec-id
```

#### Open voting on a draft specification

```clarity
;; Only the proposer or contract owner may call this
(contract-call? .StandardDAO open-voting u1)
```

#### Cast a vote

```clarity
;; Vote YES on spec u1
(contract-call? .StandardDAO cast-vote u1 true)

;; Vote NO on spec u1
(contract-call? .StandardDAO cast-vote u1 false)
```

#### Preview the current outcome (read-only, no state change)

```clarity
(contract-call? .StandardDAO preview-outcome u1)
```

#### Finalize a specification after the voting period ends

```clarity
;; Anyone may call this once the voting period has elapsed
(contract-call? .StandardDAO finalize-spec u1)
;; Returns (ok true) if ratified, (ok false) if rejected
```

#### Withdraw a draft specification

```clarity
;; Only the proposer may withdraw a spec that has not yet entered voting
(contract-call? .StandardDAO withdraw-spec u1)
```

#### Unstake STX

```clarity
;; Withdraw 2 STX (2,000,000 micro-STX) from your stake
(contract-call? .StandardDAO unstake u2000000)
```

### Read-Only Queries

```clarity
;; Get member record
(contract-call? .StandardDAO get-member 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5)

;; Get specification record by ID
(contract-call? .StandardDAO get-spec u1)

;; Get a specific vote record
(contract-call? .StandardDAO get-vote u1 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5)

;; Get total number of specifications submitted
(contract-call? .StandardDAO get-spec-count)

;; Get total STX staked across all members (micro-STX)
(contract-call? .StandardDAO get-total-staked)

;; Get current governance parameters
(contract-call? .StandardDAO get-governance-params)
```

### Running Tests

```bash
cd StandardDAO_contract
npm test
```

---

## Contract Functions

### Public Functions

#### `stake (amount uint) -> (response bool uint)`

Stakes `amount` micro-STX from the caller's wallet into the contract. If the caller is not yet a member, a new member record is created. If already a member, `amount` is added to the existing stake. The caller must provide at least `MIN-STAKE-AMOUNT` (1,000,000 micro-STX) per call.

**Parameters:**
- `amount` — The quantity of micro-STX to stake. Must be >= 1,000,000.

**Errors:** `ERR-INSUFFICIENT-STAKE`

---

#### `unstake (amount uint) -> (response bool uint)`

Withdraws `amount` micro-STX from the caller's stake and returns it to the caller's wallet. If the remaining stake after withdrawal reaches zero, the member record is removed entirely.

**Parameters:**
- `amount` — The quantity of micro-STX to withdraw. Must be > 0 and <= current staked amount.

**Errors:** `ERR-NOT-MEMBER`, `ERR-ZERO-AMOUNT`, `ERR-INSUFFICIENT-STAKE`

---

#### `submit-spec (title string-ascii-64) (description string-utf8-512) -> (response uint uint)`

Submits a new technical specification. The specification is recorded with STATUS-DRAFT. Returns the assigned specification ID. Only members (principals with an active stake) may submit.

**Parameters:**
- `title` — A non-empty ASCII string of up to 64 characters identifying the specification.
- `description` — A UTF-8 string of up to 512 characters describing the specification content.

**Errors:** `ERR-NOT-MEMBER`, `ERR-INVALID-TITLE`

---

#### `open-voting (spec-id uint) -> (response bool uint)`

Transitions a specification from STATUS-DRAFT to STATUS-VOTING and records a snapshot of the total staked weight at that block. Sets the voting deadline to the current block height plus the configured `voting-period`. Only the specification's proposer or the contract owner may call this function.

**Parameters:**
- `spec-id` — The ID of the specification to open for voting.

**Errors:** `ERR-SPEC-NOT-FOUND`, `ERR-NOT-OWNER`, `ERR-VOTING-OPEN`

---

#### `withdraw-spec (spec-id uint) -> (response bool uint)`

Sets a DRAFT specification's status to STATUS-WITHDRAWN. Only available before voting opens. Only the proposer may withdraw their own specification.

**Parameters:**
- `spec-id` — The ID of the specification to withdraw.

**Errors:** `ERR-SPEC-NOT-FOUND`, `ERR-NOT-OWNER`, `ERR-VOTING-OPEN`

---

#### `cast-vote (spec-id uint) (approve bool) -> (response bool uint)`

Records the caller's vote on an active specification. Vote weight equals the caller's staked amount at the time of the vote. Each member may vote at most once per specification.

**Parameters:**
- `spec-id` — The ID of the specification to vote on.
- `approve` — `true` to cast a YES vote; `false` to cast a NO vote.

**Errors:** `ERR-SPEC-NOT-FOUND`, `ERR-NOT-MEMBER`, `ERR-VOTING-CLOSED`, `ERR-ALREADY-VOTED`

---

#### `finalize-spec (spec-id uint) -> (response bool uint)`

Finalizes a specification after its voting period has elapsed. Computes whether the quorum and approval threshold were met using the weight snapshot taken at `open-voting`. Sets the specification status to STATUS-RATIFIED or STATUS-REJECTED and returns `(ok true)` for ratification or `(ok false)` for rejection. Any principal may call this function.

**Ratification logic:**
```
participated  = yes-weight + no-weight
quorum-req    = total-weight-snapshot * quorum-pct / 100
approval-req  = participated * approval-pct / 100

ratified = (participated >= quorum-req) AND (yes-weight >= approval-req)
```

**Parameters:**
- `spec-id` — The ID of the specification to finalize.

**Errors:** `ERR-SPEC-NOT-FOUND`, `ERR-VOTING-CLOSED`, `ERR-VOTING-OPEN`

---

#### `set-voting-period (blocks uint) -> (response bool uint)`

Updates the voting period (in blocks) used for all future voting rounds. Does not affect specifications already in STATUS-VOTING. Only the contract owner may call this.

**Parameters:**
- `blocks` — New voting period length in blocks. Must be > 0.

**Errors:** `ERR-NOT-OWNER`, `ERR-ZERO-AMOUNT`

---

#### `set-quorum-pct (pct uint) -> (response bool uint)`

Updates the quorum percentage required for ratification. Only the contract owner may call this.

**Parameters:**
- `pct` — New quorum percentage. Must be between 1 and 100 inclusive.

**Errors:** `ERR-NOT-OWNER`, `ERR-INVALID-QUORUM`

---

#### `set-approval-pct (pct uint) -> (response bool uint)`

Updates the approval threshold percentage required for ratification. Only the contract owner may call this.

**Parameters:**
- `pct` — New approval percentage. Must be between 1 and 100 inclusive.

**Errors:** `ERR-NOT-OWNER`, `ERR-INVALID-THRESHOLD`

---

### Read-Only Functions

#### `get-member (who principal) -> (optional {...})`

Returns the member record for `who`, or `none` if the principal is not a member.

**Return fields:**
- `staked-amount` — Current staked balance in micro-STX.
- `joined-at` — Block height at which the member first staked.
- `spec-count` — Number of specifications submitted by this member.

---

#### `get-spec (spec-id uint) -> (optional {...})`

Returns the full specification record for the given ID, or `none` if not found.

**Return fields:**
- `title`, `description`, `proposer`, `status`
- `submitted-at` — Block height of initial submission.
- `voting-ends-at` — Block height at which voting closes (0 until voting is opened).
- `yes-weight`, `no-weight` — Accumulated stake weights.
- `total-weight-snapshot` — Total staked weight at time voting was opened.

---

#### `get-vote (spec-id uint) (voter principal) -> (optional {...})`

Returns the vote record for a specific voter on a specific specification, or `none` if no vote was cast.

**Return fields:**
- `approve` — Whether the vote was YES (`true`) or NO (`false`).
- `weight` — The staked amount of the voter at the time of the vote.

---

#### `get-spec-count -> uint`

Returns the total number of specifications ever submitted (including drafts, withdrawn, ratified, and rejected).

---

#### `get-total-staked -> uint`

Returns the current total micro-STX staked across all active members.

---

#### `get-governance-params -> {...}`

Returns the current governance configuration.

**Return fields:**
- `voting-period` — Current voting period in blocks.
- `quorum-pct` — Current quorum percentage.
- `approval-pct` — Current approval threshold percentage.
- `min-stake` — Minimum stake amount in micro-STX (constant: 1,000,000).

---

#### `preview-outcome (spec-id uint) -> (response {...} uint)`

Returns a projection of the ratification outcome for a specification based on current vote tallies without modifying any state. Useful for monitoring an ongoing vote or verifying the result before calling `finalize-spec`.

**Return fields:**
- `spec-id`, `status`
- `yes-weight`, `no-weight`, `participated`
- `quorum-req` — Minimum participation weight required.
- `approval-req` — Minimum yes-weight required among participants.
- `quorum-met` — Whether current participation meets quorum.
- `threshold-met` — Whether current yes-weight meets the approval threshold.
- `voting-ends-at` — Block height at which the voting period closes.

---

## Deployment Guide

### Local Development (Devnet)

1. Ensure Docker is running (Clarinet devnet requires Docker).

2. Start the local devnet:

```bash
cd StandardDAO_contract
clarinet devnet start
```

This launches a local Stacks node, Bitcoin node, and Stacks API. The deployer account is funded with test STX.

3. Deploy the contract:

```bash
clarinet deploy --devnet
```

4. Interact with the contract via the Clarinet console or an application connecting to `http://localhost:3999`.

### Testnet Deployment

1. Obtain testnet STX from the [Stacks Testnet Faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

2. Configure your deployer key in `settings/Testnet.toml`.

3. Deploy to testnet:

```bash
clarinet deploy --testnet
```

4. Confirm the deployment on the [Stacks Testnet Explorer](https://explorer.hiro.so/?chain=testnet).

### Mainnet Deployment

1. Ensure the deployer account holds sufficient STX to cover deployment fees.

2. Review and configure `settings/Mainnet.toml` with the deployer account.

3. Run a final check:

```bash
clarinet check
```

4. Deploy to mainnet:

```bash
clarinet deploy --mainnet
```

5. Confirm the deployed contract address on the [Stacks Explorer](https://explorer.hiro.so/).

6. Record the deployed contract address. The `CONTRACT-OWNER` is fixed at deployment time as the deployer's principal and cannot be changed.

---

## Security Notes

### Owner Privilege

The `CONTRACT-OWNER` constant is set to `tx-sender` at deployment time and is immutable. The owner has exclusive authority to adjust governance parameters (`set-voting-period`, `set-quorum-pct`, `set-approval-pct`). Governance parameter changes apply only to future voting rounds and do not retroactively affect active specifications. Transfer of ownership is not supported; the deployer wallet must be secured accordingly.

### Total Weight Snapshot

When `open-voting` is called, the contract captures a snapshot of `total-staked` at that block height. This snapshot is used as the denominator for quorum calculations throughout the voting period. This design prevents late staking from artificially inflating or deflating the quorum threshold mid-vote, but it also means that stakes added after voting opens do not increase the quorum requirement.

### Unstaking During Active Votes

The contract does not currently lock a member's stake while their submitted specifications are in STATUS-VOTING. A member may reduce their stake after opening a vote. Votes already cast retain the weight recorded at cast time, but the reduced stake affects the member's weight in future votes on the same or other specifications during the same period. A full staking lockout mechanism can be added on top of this contract if required.

### Integer Arithmetic

The contract uses integer division (`/`) for percentage calculations. Because Clarity does not support floating-point arithmetic, all percentage values are computed as `(value * pct) / 100`. This introduces a maximum rounding error of 1 unit per calculation. For very small total staked values, this rounding could affect threshold computations, but it becomes negligible at realistic stake amounts.

### Vote Finality

Votes are permanently recorded and cannot be changed or retracted. Once `finalize-spec` is called and the status transitions to STATUS-RATIFIED or STATUS-REJECTED, the outcome is immutable on-chain.

### Permissionless Finalization

`finalize-spec` can be called by any principal after the voting period ends. This ensures ratification is not dependent on the proposer or owner, but also means any actor can trigger the final status update. The function is idempotent only in that it will revert if the specification is not in STATUS-VOTING, preventing double finalization.

### Minimum Stake Enforcement

The 1 STX minimum stake per `stake` call prevents dust registrations but does not prevent a member from unstaking to near zero over time. Communities should monitor member stake levels if meaningful governance weight thresholds are required.

### Auditing

Before mainnet deployment, this contract should undergo a formal third-party security audit. Key areas to evaluate include the quorum and threshold arithmetic, the snapshot mechanism, the unstaking behavior relative to active voting periods, and the owner privilege surface.

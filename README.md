# GiveDAO

Philanthropic allocation governance with donor-weighted voting and impact measurement oracles for transparent giving.

GiveDAO is a decentralized autonomous organization built on the Stacks blockchain that enables communities to collectively govern charitable fund allocation. Donors contribute STX to a shared treasury, earn proportional voting power, and participate in on-chain governance to direct funds to charitable recipients. Authorized impact oracles verify real-world outcomes by submitting structured reports after each funded proposal is executed.

---

## Table of Contents

- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions Documentation](#contract-functions-documentation)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

---

## Features

**Donor-Weighted Voting**
Each STX donated earns one unit of voting power. Repeated donations accumulate weight, giving long-term contributors greater influence. Voting power is non-transferable and tied to the contributing address.

**On-Chain Proposal Lifecycle**
Registered donors create charitable allocation proposals specifying a recipient address and STX amount. Each proposal moves through a defined lifecycle: Active, then Passed or Rejected after the voting deadline, then Executed or Cancelled. State transitions are enforced entirely by the contract.

**Permissionless Finalization and Execution**
Any account can call `finalize-proposal` or `execute-proposal` after the relevant conditions are met. No privileged intermediary is required to advance a proposal once voting concludes or a proposal passes, reducing centralization and censorship risk.

**Quorum and Pass Threshold Enforcement**
A proposal passes only when total weighted votes reach at least 10% of all registered vote weight (quorum) and at least 50% of votes cast are in favor. Both thresholds must be satisfied simultaneously.

**Impact Measurement Oracle System**
After a proposal is executed, contract-owner-authorized oracle accounts submit structured impact reports containing a 0-100 composite impact score, a beneficiary count, and a narrative summary. Reports are stored on-chain, making outcome data publicly auditable.

**Transparent Treasury Management**
All STX donations flow directly into the contract's own principal. Treasury balance, total donated, and total distributed are readable by anyone through read-only functions, providing a complete financial audit trail without any off-chain components.

**Immutable Vote Records**
Each vote is stored in a ledger keyed by proposal ID and voter address, preventing double voting and providing a permanent, transparent record of every voting decision.

---

## Technical Specifications

| Parameter              | Value                                    |
|------------------------|------------------------------------------|
| Blockchain             | Stacks                                   |
| Smart Contract Language | Clarity v3                              |
| Contract Name          | GiveDAO                                  |
| Contract Version       | 1.0.0                                    |
| Clarity Epoch          | Latest                                   |
| Voting Period          | 1,440 blocks (approximately 10 days)     |
| Quorum Threshold       | 10% of total registered vote weight      |
| Pass Threshold         | 50% of votes cast must be FOR            |
| Minimum Donation       | 1,000,000 microSTX (1 STX)              |
| Vote Weight Formula    | 1 weight unit per 1 STX donated          |
| Impact Score Range     | 0 to 100 (integer, inclusive)            |
| Development Toolchain  | Clarinet, Clarinet JS SDK                |
| Test Framework         | Vitest with vitest-environment-clarinet  |

### Governance Parameters (Basis Points)

| Constant    | Value | Meaning                              |
|-------------|-------|--------------------------------------|
| QUORUM-BPS  | 1000  | 10% of total vote weight required    |
| PASS-BPS    | 5000  | 50% of votes cast must be FOR        |

### Proposal Status Codes

| Status    | Value | Description                                           |
|-----------|-------|-------------------------------------------------------|
| ACTIVE    | 1     | Proposal is open for voting                           |
| PASSED    | 2     | Quorum and pass threshold met after voting deadline   |
| REJECTED  | 3     | Failed to meet quorum or pass threshold               |
| EXECUTED  | 4     | Treasury funds transferred to recipient               |
| CANCELLED | 5     | Cancelled by contract owner before voting ended       |

### Error Codes

| Error Constant          | Code | Trigger Condition                                          |
|-------------------------|------|------------------------------------------------------------|
| ERR-NOT-AUTHORIZED      | 100  | Caller is not the contract owner                           |
| ERR-NOT-REGISTERED      | 101  | Caller has not donated and is not a registered donor       |
| ERR-INVALID-AMOUNT      | 102  | Donation is below 1 STX or proposal amount is zero        |
| ERR-PROPOSAL-NOT-FOUND  | 103  | Specified proposal ID does not exist                       |
| ERR-PROPOSAL-NOT-ACTIVE | 104  | Proposal is not in ACTIVE status                           |
| ERR-ALREADY-VOTED       | 105  | Caller has already cast a vote on this proposal            |
| ERR-VOTING-ENDED        | 106  | Voting deadline has passed                                 |
| ERR-VOTING-ONGOING      | 107  | Voting period has not yet concluded                        |
| ERR-PROPOSAL-NOT-PASSED | 108  | Proposal status is not PASSED                              |
| ERR-INSUFFICIENT-FUNDS  | 109  | Treasury balance is insufficient for requested amount      |
| ERR-ALREADY-ORACLE      | 110  | Address is already an active oracle                        |
| ERR-NOT-ORACLE          | 111  | Address is not an authorized oracle reporter               |
| ERR-PROPOSAL-NOT-EXEC   | 112  | Proposal has not yet been executed                         |
| ERR-REPORT-EXISTS       | 113  | An impact report already exists for this proposal          |
| ERR-NO-VOTE-WEIGHT      | 114  | Voter's current vote weight is zero                        |
| ERR-INVALID-SCORE       | 115  | Impact score exceeds the maximum value of 100              |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2 or later
- Node.js v18 or later
- npm v9 or later

### Install Clarinet

**macOS (Homebrew)**
```bash
brew install clarinet
```

**Using the Install Script**
```bash
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
cargo install clarinet-cli
```

**Windows / Linux (Binary)**

Download the latest release from the [Clarinet GitHub Releases](https://github.com/hirosystems/clarinet/releases) page and add the binary to your system PATH.

### Clone and Set Up the Project

```bash
git clone <repository-url>
cd GiveDAO/GiveDAO_contract
npm install
```

### Verify the Setup

```bash
clarinet check
```

This validates the Clarity contract syntax and configuration. A clean output with no errors confirms the project is ready.

---

## Usage Examples

All examples below use the Clarinet REPL or the Clarinet JS SDK. STX amounts are expressed in microSTX (1 STX = 1,000,000 microSTX).

### Starting the Clarinet REPL

```bash
cd GiveDAO_contract
clarinet console
```

### 1. Donate STX and Earn Voting Weight

Donate 10 STX (10,000,000 microSTX) to the DAO treasury. This registers the caller as a donor and grants 10 units of voting power.

```clarity
(contract-call? .GiveDAO donate u10000000)
```

Expected response: `(ok true)`

Donating again increases the existing donor's weight cumulatively.

```clarity
;; Donate an additional 5 STX (5,000,000 microSTX)
(contract-call? .GiveDAO donate u5000000)
```

### 2. Create a Charitable Allocation Proposal

A registered donor proposes allocating 5 STX to a charitable recipient.

```clarity
(contract-call? .GiveDAO create-proposal
  "Clean Water Initiative"
  "Fund installation of water filtration systems in underserved communities."
  'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG
  u5000000)
```

Expected response: `(ok u1)` — returns the newly created proposal ID.

### 3. Cast a Vote

A registered donor votes FOR proposal ID 1.

```clarity
(contract-call? .GiveDAO cast-vote u1 true)
```

Vote AGAINST proposal ID 1.

```clarity
(contract-call? .GiveDAO cast-vote u1 false)
```

Expected response: `(ok true)`

### 4. Preview the Current Proposal Outcome

Check whether a proposal would currently pass based on live vote tallies, without advancing the state.

```clarity
(contract-call? .GiveDAO check-proposal-outcome u1)
```

Example response:
```clarity
(ok {
  quorum-reached: true,
  vote-passed: true,
  votes-for: u10,
  votes-against: u2,
  total-votes: u12
})
```

### 5. Finalize a Proposal

Call after the voting deadline (block height exceeds `created-at + 1440`). Anyone may call this.

```clarity
(contract-call? .GiveDAO finalize-proposal u1)
```

Expected response: `(ok true)`. The proposal status is updated to PASSED or REJECTED.

### 6. Execute a Passed Proposal

Transfer funds from the treasury to the recipient. Anyone may call this once the proposal is PASSED.

```clarity
(contract-call? .GiveDAO execute-proposal u1)
```

Expected response: `(ok true)`. STX is transferred and status becomes EXECUTED.

### 7. Submit an Impact Report (Oracle)

An authorized oracle submits a post-execution report for proposal ID 1.

```clarity
(contract-call? .GiveDAO submit-impact-report
  u1
  u85
  u2400
  "Installed 12 filtration units serving 2,400 beneficiaries across 3 villages. Water quality tests confirm compliance with WHO standards.")
```

Expected response: `(ok true)`

### 8. Query DAO Statistics

```clarity
(contract-call? .GiveDAO get-dao-stats)
```

Example response:
```clarity
{
  total-donated: u25000000,
  total-distributed: u5000000,
  total-vote-weight: u25,
  proposal-count: u1,
  donor-count: u3,
  treasury-balance: u20000000
}
```

### 9. Query a Donor Profile

```clarity
(contract-call? .GiveDAO get-donor 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5)
```

Example response:
```clarity
(some {
  total-donated: u10000000,
  vote-weight: u10,
  proposals-created: u1,
  votes-cast: u2,
  registered-at: u1050
})
```

### 10. Check Voting Power

```clarity
(contract-call? .GiveDAO get-voting-power 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5)
```

Returns the integer vote weight, or `u0` if the address is not a donor.

---

## Contract Functions Documentation

### Public Functions

#### `donate`

```clarity
(define-public (donate (amount uint))
```

Transfers `amount` microSTX from the caller to the contract treasury. Registers the caller as a donor on first call. Subsequent calls increment the existing donor's `total-donated` and `vote-weight`. Updates the global `total-donated` and `total-vote-weight` counters.

**Parameters**
- `amount` — microSTX to donate. Must be at least 1,000,000 (1 STX).

**Returns** `(ok true)` on success.

**Errors**
- `ERR-INVALID-AMOUNT (u102)` — amount is below the 1 STX minimum.

---

#### `create-proposal`

```clarity
(define-public (create-proposal
    (title       (string-ascii 100))
    (description (string-ascii 500))
    (recipient   principal)
    (amount      uint))
```

Creates a new charitable allocation proposal. The caller must be a registered donor. The treasury must hold at least `amount` microSTX at the time of creation. The voting deadline is set to the current block height plus 1,440 blocks.

**Parameters**
- `title` — Short proposal title (max 100 ASCII characters).
- `description` — Full proposal description (max 500 ASCII characters).
- `recipient` — Stacks principal to receive funds upon execution.
- `amount` — microSTX to transfer to the recipient if the proposal passes.

**Returns** `(ok proposal-id)` where `proposal-id` is the newly assigned proposal identifier.

**Errors**
- `ERR-NOT-REGISTERED (u101)` — caller is not a registered donor.
- `ERR-INVALID-AMOUNT (u102)` — amount is zero.
- `ERR-INSUFFICIENT-FUNDS (u109)` — treasury balance is less than `amount`.

---

#### `cast-vote`

```clarity
(define-public (cast-vote (proposal-id uint) (vote-for bool))
```

Records a weighted vote on an active proposal. Each donor may vote once per proposal. The donor's full current `vote-weight` is applied. Voting FOR increments `votes-for`; voting AGAINST increments `votes-against`.

**Parameters**
- `proposal-id` — Identifier of the proposal to vote on.
- `vote-for` — `true` to vote FOR; `false` to vote AGAINST.

**Returns** `(ok true)` on success.

**Errors**
- `ERR-PROPOSAL-NOT-FOUND (u103)` — proposal ID does not exist.
- `ERR-NOT-REGISTERED (u101)` — caller is not a registered donor.
- `ERR-PROPOSAL-NOT-ACTIVE (u104)` — proposal is not in ACTIVE status.
- `ERR-VOTING-ENDED (u106)` — current block height exceeds the voting deadline.
- `ERR-ALREADY-VOTED (u105)` — caller has already voted on this proposal.
- `ERR-NO-VOTE-WEIGHT (u114)` — caller's vote weight is zero.

---

#### `finalize-proposal`

```clarity
(define-public (finalize-proposal (proposal-id uint))
```

Evaluates a proposal after its voting deadline and transitions its status to PASSED or REJECTED. A proposal passes when both quorum (total weighted votes >= 10% of `total-vote-weight`) and the pass threshold (FOR votes >= 50% of total votes cast) are met. Callable by any account permissionlessly after the deadline.

**Parameters**
- `proposal-id` — Identifier of the proposal to finalize.

**Returns** `(ok true)` on success.

**Errors**
- `ERR-PROPOSAL-NOT-FOUND (u103)` — proposal ID does not exist.
- `ERR-PROPOSAL-NOT-ACTIVE (u104)` — proposal is not in ACTIVE status.
- `ERR-VOTING-ONGOING (u107)` — current block height is at or before the voting deadline.

---

#### `execute-proposal`

```clarity
(define-public (execute-proposal (proposal-id uint))
```

Executes a PASSED proposal by transferring the specified `amount` of microSTX from the treasury to the `recipient` principal. Updates the proposal status to EXECUTED, records `executed-at` block height, and increments `total-distributed`. Callable by any account permissionlessly.

**Parameters**
- `proposal-id` — Identifier of the proposal to execute.

**Returns** `(ok true)` on success.

**Errors**
- `ERR-PROPOSAL-NOT-FOUND (u103)` — proposal ID does not exist.
- `ERR-PROPOSAL-NOT-PASSED (u108)` — proposal status is not PASSED.
- `ERR-INSUFFICIENT-FUNDS (u109)` — treasury balance dropped below the required amount since proposal creation.

---

#### `cancel-proposal`

```clarity
(define-public (cancel-proposal (proposal-id uint))
```

Cancels an ACTIVE proposal before its voting deadline. Restricted to the contract owner. Sets proposal status to CANCELLED. Funds are not moved; the treasury balance is unaffected.

**Parameters**
- `proposal-id` — Identifier of the proposal to cancel.

**Returns** `(ok true)` on success.

**Errors**
- `ERR-NOT-AUTHORIZED (u100)` — caller is not the contract owner.
- `ERR-PROPOSAL-NOT-FOUND (u103)` — proposal ID does not exist.
- `ERR-PROPOSAL-NOT-ACTIVE (u104)` — proposal is not in ACTIVE status.

---

#### `add-oracle`

```clarity
(define-public (add-oracle (oracle principal))
```

Authorizes a new principal to submit impact reports. Restricted to the contract owner. The oracle address must not already be active.

**Parameters**
- `oracle` — Stacks principal to authorize as an impact reporter.

**Returns** `(ok true)` on success.

**Errors**
- `ERR-NOT-AUTHORIZED (u100)` — caller is not the contract owner.
- `ERR-ALREADY-ORACLE (u110)` — the address is already an active oracle.

---

#### `remove-oracle`

```clarity
(define-public (remove-oracle (oracle principal))
```

Revokes an oracle's reporting authorization by setting its `active` flag to `false`. The oracle entry is preserved for historical reference. Restricted to the contract owner.

**Parameters**
- `oracle` — Stacks principal whose authorization to revoke.

**Returns** `(ok true)` on success.

**Errors**
- `ERR-NOT-AUTHORIZED (u100)` — caller is not the contract owner.
- `ERR-NOT-ORACLE (u111)` — no oracle record found for this address.

---

#### `submit-impact-report`

```clarity
(define-public (submit-impact-report
    (proposal-id           uint)
    (impact-score          uint)
    (beneficiaries-reached uint)
    (report-summary        (string-ascii 500)))
```

Submits a structured impact report for a proposal that has been executed. Only callable by an active, authorized oracle. Only one report is accepted per proposal; the first valid submission is final. Increments the oracle's `reports-submitted` counter.

**Parameters**
- `proposal-id` — Identifier of the executed proposal to report on.
- `impact-score` — Composite impact score from 0 to 100 (inclusive).
- `beneficiaries-reached` — Number of individuals or entities reached by the funded initiative.
- `report-summary` — Narrative outcome description (max 500 ASCII characters).

**Returns** `(ok true)` on success.

**Errors**
- `ERR-PROPOSAL-NOT-FOUND (u103)` — proposal ID does not exist.
- `ERR-NOT-ORACLE (u111)` — caller is not an authorized oracle.
- `ERR-PROPOSAL-NOT-EXEC (u112)` — proposal has not yet been executed.
- `ERR-REPORT-EXISTS (u113)` — an impact report already exists for this proposal.
- `ERR-INVALID-SCORE (u115)` — impact score exceeds 100.

---

### Read-Only Functions

#### `get-donor`

```clarity
(define-read-only (get-donor (addr principal))
```

Returns the full donor profile for the given address, or `none` if the address has never donated.

**Response fields**: `total-donated`, `vote-weight`, `proposals-created`, `votes-cast`, `registered-at`.

---

#### `get-proposal`

```clarity
(define-read-only (get-proposal (proposal-id uint))
```

Returns the full proposal record, or `none` if the proposal ID does not exist.

**Response fields**: `proposer`, `title`, `description`, `recipient`, `amount`, `votes-for`, `votes-against`, `status`, `created-at`, `voting-deadline`, `executed-at`.

---

#### `get-vote`

```clarity
(define-read-only (get-vote (proposal-id uint) (voter principal))
```

Returns the vote record for a specific voter on a specific proposal, or `none` if no vote has been cast.

**Response fields**: `vote-for`, `weight`.

---

#### `get-oracle-info`

```clarity
(define-read-only (get-oracle-info (oracle principal))
```

Returns oracle metadata for the given address, or `none` if the address has never been registered as an oracle.

**Response fields**: `active`, `reports-submitted`, `added-at`.

---

#### `get-impact-report`

```clarity
(define-read-only (get-impact-report (proposal-id uint))
```

Returns the impact report for the given executed proposal, or `none` if no report has been submitted.

**Response fields**: `oracle`, `impact-score`, `beneficiaries-reached`, `report-summary`, `submitted-at`.

---

#### `get-voting-power`

```clarity
(define-read-only (get-voting-power (addr principal))
```

Returns the current `vote-weight` of any address, or `u0` if the address is not a registered donor.

---

#### `get-dao-stats`

```clarity
(define-read-only (get-dao-stats)
```

Returns a summary of DAO-wide metrics.

**Response fields**: `total-donated`, `total-distributed`, `total-vote-weight`, `proposal-count`, `donor-count`, `treasury-balance`.

---

#### `check-proposal-outcome`

```clarity
(define-read-only (check-proposal-outcome (proposal-id uint))
```

Previews whether a proposal currently satisfies quorum and the pass threshold based on its live vote tallies. Does not modify state.

**Returns** `(ok { quorum-reached, vote-passed, votes-for, votes-against, total-votes })`.

---

#### `is-oracle`

```clarity
(define-read-only (is-oracle (addr principal))
```

Returns `true` if the address holds active oracle authorization, `false` otherwise.

---

#### `get-proposal-count`

```clarity
(define-read-only (get-proposal-count)
```

Returns the total number of proposals ever created as a `uint`.

---

#### `get-treasury-balance`

```clarity
(define-read-only (get-treasury-balance)
```

Returns the current STX balance of the contract treasury in microSTX.

---

## Deployment Guide

### Local Development with Devnet

1. Start a local Stacks devnet environment.

```bash
cd GiveDAO_contract
clarinet devnet start
```

This spins up a local Bitcoin node, Stacks node, Stacks API, and Stacks Explorer using Docker. The deployer account is pre-funded with test STX as defined in `settings/Devnet.toml`.

2. Deploy the contract to devnet.

```bash
clarinet deployments apply --devnet
```

3. Interact with the deployed contract through the Clarinet REPL.

```bash
clarinet console
```

### Running Tests

```bash
cd GiveDAO_contract
npm run test
```

Run tests with coverage and cost reports.

```bash
npm run test:report
```

Watch mode — re-runs tests automatically when contract or test files change.

```bash
npm run test:watch
```

### Testnet Deployment

1. Open `settings/Testnet.toml` and replace the placeholder mnemonic with your actual testnet wallet mnemonic. Keep this file out of version control.

```toml
[accounts.deployer]
mnemonic = "<YOUR PRIVATE TESTNET MNEMONIC HERE>"
```

2. Fund the deployer address with Testnet STX from the [Stacks Testnet Faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

3. Apply the deployment plan to testnet.

```bash
clarinet deployments apply --testnet
```

4. Verify deployment on the [Stacks Testnet Explorer](https://explorer.hiro.so/?chain=testnet) by searching for the deployer's address.

### Mainnet Deployment

1. Replace the deployer mnemonic in `settings/Mainnet.toml` with your mainnet wallet credentials. Never commit this file.

2. Ensure the deployer address holds sufficient STX to cover deployment fees (see `deployment_fee_rate` in `Mainnet.toml`).

3. Apply the deployment plan to mainnet.

```bash
clarinet deployments apply --mainnet
```

4. Verify the contract on the [Stacks Explorer](https://explorer.hiro.so/).

5. Record the deployed contract address and publish it to your community before announcing any oracle addresses or inviting donors.

### Post-Deployment Checklist

- [ ] Verify the contract is deployed and the ABI is readable on the explorer.
- [ ] Confirm `CONTRACT-OWNER` is set to the intended deployer address (it is fixed at deploy time).
- [ ] Authorize at least one trusted oracle using `add-oracle`.
- [ ] Announce the contract address, governance parameters, and oracle addresses to the donor community.
- [ ] Confirm read-only functions return expected initial values (`get-dao-stats` should show all zeros except `treasury-balance`).

---

## Security Notes

### Contract Owner Privileges

The `CONTRACT-OWNER` constant is set to `tx-sender` at deploy time and is immutable. The owner has three privileged capabilities: cancelling active proposals, adding oracle addresses, and removing oracle addresses. There is no ownership transfer mechanism. Choose the deployer wallet carefully and secure its private key.

### No Withdrawal Mechanism

Donors cannot withdraw STX once donated. The treasury is exclusively disbursed through governance proposals that pass the quorum and vote threshold requirements. This design enforces commitment to the DAO's philanthropic purpose.

### Treasury Balance Validation at Proposal Creation

`create-proposal` checks that the treasury holds at least the requested `amount` at the time of proposal creation. However, the treasury balance can decrease between proposal creation and execution if multiple overlapping proposals are created. The `execute-proposal` function performs a second balance check at execution time and will fail with `ERR-INSUFFICIENT-FUNDS` if the balance is insufficient. Governance participants should be aware of this and avoid over-committing the treasury across simultaneous proposals.

### Single Impact Report Per Proposal

Only one impact report is accepted per executed proposal. The first valid submission from any active oracle is final and cannot be replaced or amended. Governance participants should ensure oracle accountability before granting authorization.

### Oracle Trust Model

Impact oracles are trusted parties authorized by the contract owner. Oracle reports are stored on-chain but are not independently verified by the contract itself; the impact score and beneficiary count are self-reported by the oracle. Communities should establish off-chain accountability mechanisms for oracle selection, rotation, and dispute resolution.

### Voting Weight is Cumulative and Non-Transferable

Voting power reflects total lifetime STX donated from a given address. It does not decay, expire, or transfer. A donor who donated once in the past retains all accumulated voting weight. This incentivizes early and sustained contribution but may concentrate voting power over time.

### One Vote Per Donor Per Proposal

The contract prevents double voting by checking the `votes` map before recording a vote. However, a donor's voting weight at the time of voting is used, not at proposal creation. Donors who donate additional STX after a proposal is created but before voting will cast a heavier vote.

### Permissionless Finalization

Anyone can finalize or execute a proposal once the conditions are met. While this prevents the owner from blocking governance outcomes, it also means proposals may be finalized or executed at any time by any account. Users should monitor proposals near their deadlines.

### No Timelock on Execution

Passed proposals can be executed immediately with no mandatory delay. Communities requiring a governance timelock between passing and execution should consider deploying an additional wrapper contract or enforcing a social convention.

### Mnemonic Security

Never commit `settings/Testnet.toml` or `settings/Mainnet.toml` with real mnemonics to version control. Add them to `.gitignore` before adding wallet credentials. The `Devnet.toml` mnemonics are publicly known test keys and must never be used on testnet or mainnet.

### Static Analysis

The project is configured with Clarinet's `check_checker` analysis pass, which helps detect common Clarity vulnerabilities. Run `clarinet check` before any deployment to ensure the contract passes static analysis.

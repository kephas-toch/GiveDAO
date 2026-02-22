;; title: GiveDAO
;; version: 1.0.0
;; summary: Philanthropic allocation governance with donor-weighted voting and impact measurement oracles
;; description: A transparent charitable giving DAO where donors gain voting power proportional to
;;              their STX contributions, governance proposals direct treasury funds to charitable
;;              recipients, and authorized impact oracles verify real-world outcomes on-chain.

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED       (err u100))
(define-constant ERR-NOT-REGISTERED       (err u101))
(define-constant ERR-INVALID-AMOUNT       (err u102))
(define-constant ERR-PROPOSAL-NOT-FOUND   (err u103))
(define-constant ERR-PROPOSAL-NOT-ACTIVE  (err u104))
(define-constant ERR-ALREADY-VOTED        (err u105))
(define-constant ERR-VOTING-ENDED         (err u106))
(define-constant ERR-VOTING-ONGOING       (err u107))
(define-constant ERR-PROPOSAL-NOT-PASSED  (err u108))
(define-constant ERR-INSUFFICIENT-FUNDS   (err u109))
(define-constant ERR-ALREADY-ORACLE       (err u110))
(define-constant ERR-NOT-ORACLE           (err u111))
(define-constant ERR-PROPOSAL-NOT-EXEC    (err u112))
(define-constant ERR-REPORT-EXISTS        (err u113))
(define-constant ERR-NO-VOTE-WEIGHT       (err u114))
(define-constant ERR-INVALID-SCORE        (err u115))

;; Proposal lifecycle statuses
(define-constant STATUS-ACTIVE    u1)
(define-constant STATUS-PASSED    u2)
(define-constant STATUS-REJECTED  u3)
(define-constant STATUS-EXECUTED  u4)
(define-constant STATUS-CANCELLED u5)

;; Governance parameters
(define-constant VOTING-PERIOD    u1440)  ;; ~10 days at 144 blocks/day
(define-constant QUORUM-BPS       u1000)  ;; 10% of total vote weight (basis points)
(define-constant PASS-BPS         u5000)  ;; 50% of votes cast must be FOR (basis points)
(define-constant MIN-DONATION     u1000000) ;; 1 STX minimum donation

;; ============================================================
;; DATA VARS
;; ============================================================

(define-data-var total-donated     uint u0)
(define-data-var total-distributed uint u0)
(define-data-var total-vote-weight uint u0)
(define-data-var proposal-count    uint u0)
(define-data-var donor-count       uint u0)

;; ============================================================
;; DATA MAPS
;; ============================================================

;; Donor registry - contributions and derived voting power
(define-map donors
  { donor: principal }
  {
    total-donated:      uint,  ;; lifetime STX donated (in microSTX)
    vote-weight:        uint,  ;; 1 weight unit per 1 STX donated
    proposals-created:  uint,
    votes-cast:         uint,
    registered-at:      uint   ;; stacks-block-height of first donation
  }
)

;; Charitable allocation proposals
(define-map proposals
  { proposal-id: uint }
  {
    proposer:       principal,
    title:          (string-ascii 100),
    description:    (string-ascii 500),
    recipient:      principal,
    amount:         uint,       ;; microSTX to send upon execution
    votes-for:      uint,       ;; accumulated weighted FOR votes
    votes-against:  uint,       ;; accumulated weighted AGAINST votes
    status:         uint,
    created-at:     uint,
    voting-deadline: uint,
    executed-at:    uint
  }
)

;; Vote ledger - prevents double voting; stores weight used
(define-map votes
  { proposal-id: uint, voter: principal }
  { vote-for: bool, weight: uint }
)

;; Authorized impact measurement oracle addresses
(define-map oracle-reporters
  { oracle: principal }
  { active: bool, reports-submitted: uint, added-at: uint }
)

;; On-chain impact reports submitted by oracles post-execution
(define-map impact-reports
  { proposal-id: uint }
  {
    oracle:               principal,
    impact-score:         uint,  ;; 0-100 composite impact score
    beneficiaries-reached: uint,
    report-summary:       (string-ascii 500),
    submitted-at:         uint
  }
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (donor-exists (addr principal))
  (is-some (map-get? donors { donor: addr }))
)

(define-private (oracle-active (addr principal))
  (match (map-get? oracle-reporters { oracle: addr })
    reporter (get active reporter)
    false
  )
)

;; 1 vote-weight unit per 1 STX (1,000,000 microSTX)
(define-private (weight-from-amount (amount uint))
  (/ amount u1000000)
)

;; Quorum: total weighted votes >= 10% of all registered vote weight
(define-private (quorum-reached (votes-for uint) (votes-against uint))
  (let (
    (total-votes    (+ votes-for votes-against))
    (quorum-needed  (/ (* (var-get total-vote-weight) QUORUM-BPS) u10000))
  )
    (>= total-votes quorum-needed)
  )
)

;; Pass threshold: FOR votes >= 50% of total votes cast
(define-private (vote-passed (votes-for uint) (votes-against uint))
  (let ((total-votes (+ votes-for votes-against)))
    (if (is-eq total-votes u0)
      false
      (>= (* votes-for u10000) (* total-votes PASS-BPS))
    )
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS
;; ============================================================

;; --- Donor Management ---

;; Donate STX to the DAO treasury and gain proportional voting weight.
;; Repeat donations increase weight; first donation registers the donor.
(define-public (donate (amount uint))
  (begin
    (asserts! (>= amount MIN-DONATION) ERR-INVALID-AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (let (
      (new-weight      (weight-from-amount amount))
      (existing-donor  (map-get? donors { donor: tx-sender }))
    )
      (match existing-donor
        donor
        (map-set donors { donor: tx-sender }
          (merge donor {
            total-donated: (+ (get total-donated donor) amount),
            vote-weight:   (+ (get vote-weight donor) new-weight)
          })
        )
        (begin
          (map-set donors { donor: tx-sender }
            {
              total-donated:     amount,
              vote-weight:       new-weight,
              proposals-created: u0,
              votes-cast:        u0,
              registered-at:     stacks-block-height
            }
          )
          (var-set donor-count (+ (var-get donor-count) u1))
        )
      )
      (var-set total-donated     (+ (var-get total-donated) amount))
      (var-set total-vote-weight (+ (var-get total-vote-weight) new-weight))
      (ok true)
    )
  )
)

;; --- Proposal Lifecycle ---

;; Any registered donor may propose a charitable allocation.
;; The DAO treasury must hold sufficient STX to cover the requested amount.
(define-public (create-proposal
    (title       (string-ascii 100))
    (description (string-ascii 500))
    (recipient   principal)
    (amount      uint))
  (let (
    (donor       (unwrap! (map-get? donors { donor: tx-sender }) ERR-NOT-REGISTERED))
    (proposal-id (+ (var-get proposal-count) u1))
  )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (<= amount (stx-get-balance (as-contract tx-sender))) ERR-INSUFFICIENT-FUNDS)
    (map-set proposals { proposal-id: proposal-id }
      {
        proposer:        tx-sender,
        title:           title,
        description:     description,
        recipient:       recipient,
        amount:          amount,
        votes-for:       u0,
        votes-against:   u0,
        status:          STATUS-ACTIVE,
        created-at:      stacks-block-height,
        voting-deadline: (+ stacks-block-height VOTING-PERIOD),
        executed-at:     u0
      }
    )
    (map-set donors { donor: tx-sender }
      (merge donor { proposals-created: (+ (get proposals-created donor) u1) })
    )
    (var-set proposal-count proposal-id)
    (ok proposal-id)
  )
)

;; Registered donors cast a weighted vote FOR or AGAINST an active proposal.
;; Each donor may vote once; their full current vote-weight is applied.
(define-public (cast-vote (proposal-id uint) (vote-for bool))
  (let (
    (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    (donor    (unwrap! (map-get? donors { donor: tx-sender }) ERR-NOT-REGISTERED))
    (weight   (get vote-weight donor))
  )
    (asserts! (is-eq (get status proposal) STATUS-ACTIVE)   ERR-PROPOSAL-NOT-ACTIVE)
    (asserts! (<= stacks-block-height (get voting-deadline proposal)) ERR-VOTING-ENDED)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender })) ERR-ALREADY-VOTED)
    (asserts! (> weight u0) ERR-NO-VOTE-WEIGHT)

    (map-set votes { proposal-id: proposal-id, voter: tx-sender }
      { vote-for: vote-for, weight: weight }
    )
    (if vote-for
      (map-set proposals { proposal-id: proposal-id }
        (merge proposal { votes-for: (+ (get votes-for proposal) weight) })
      )
      (map-set proposals { proposal-id: proposal-id }
        (merge proposal { votes-against: (+ (get votes-against proposal) weight) })
      )
    )
    (map-set donors { donor: tx-sender }
      (merge donor { votes-cast: (+ (get votes-cast donor) u1) })
    )
    (ok true)
  )
)

;; Finalize a proposal after its voting deadline.
;; Checks quorum and pass threshold; marks PASSED or REJECTED accordingly.
;; Anyone may call this permissionlessly once the deadline has passed.
(define-public (finalize-proposal (proposal-id uint))
  (let (
    (proposal      (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    (votes-for     (get votes-for proposal))
    (votes-against (get votes-against proposal))
  )
    (asserts! (is-eq (get status proposal) STATUS-ACTIVE) ERR-PROPOSAL-NOT-ACTIVE)
    (asserts! (> stacks-block-height (get voting-deadline proposal)) ERR-VOTING-ONGOING)
    (map-set proposals { proposal-id: proposal-id }
      (merge proposal {
        status: (if (and (quorum-reached votes-for votes-against)
                         (vote-passed votes-for votes-against))
                  STATUS-PASSED
                  STATUS-REJECTED)
      })
    )
    (ok true)
  )
)

;; Execute a PASSED proposal: transfer STX from the treasury to the charity recipient.
;; Anyone may call this permissionlessly once the proposal has passed.
(define-public (execute-proposal (proposal-id uint))
  (let (
    (proposal  (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    (amount    (get amount proposal))
    (recipient (get recipient proposal))
  )
    (asserts! (is-eq (get status proposal) STATUS-PASSED) ERR-PROPOSAL-NOT-PASSED)
    (asserts! (<= amount (stx-get-balance (as-contract tx-sender))) ERR-INSUFFICIENT-FUNDS)
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (map-set proposals { proposal-id: proposal-id }
      (merge proposal { status: STATUS-EXECUTED, executed-at: stacks-block-height })
    )
    (var-set total-distributed (+ (var-get total-distributed) amount))
    (ok true)
  )
)

;; Admin: cancel an active proposal before voting concludes.
(define-public (cancel-proposal (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
  )
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status proposal) STATUS-ACTIVE) ERR-PROPOSAL-NOT-ACTIVE)
    (map-set proposals { proposal-id: proposal-id }
      (merge proposal { status: STATUS-CANCELLED })
    )
    (ok true)
  )
)

;; --- Oracle Management ---

;; Admin: authorize a new impact measurement oracle.
(define-public (add-oracle (oracle principal))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (asserts! (not (oracle-active oracle)) ERR-ALREADY-ORACLE)
    (map-set oracle-reporters { oracle: oracle }
      { active: true, reports-submitted: u0, added-at: stacks-block-height }
    )
    (ok true)
  )
)

;; Admin: revoke an oracle's reporting authorization.
(define-public (remove-oracle (oracle principal))
  (let (
    (reporter (unwrap! (map-get? oracle-reporters { oracle: oracle }) ERR-NOT-ORACLE))
  )
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (map-set oracle-reporters { oracle: oracle }
      (merge reporter { active: false })
    )
    (ok true)
  )
)

;; --- Impact Measurement ---

;; Authorized oracle submits a structured impact report for an executed proposal.
;; Captures a 0-100 composite impact score, beneficiary count, and narrative summary.
;; Only one report per proposal is accepted; first valid submission wins.
(define-public (submit-impact-report
    (proposal-id          uint)
    (impact-score         uint)
    (beneficiaries-reached uint)
    (report-summary       (string-ascii 500)))
  (let (
    (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    (reporter (unwrap! (map-get? oracle-reporters { oracle: tx-sender }) ERR-NOT-ORACLE))
  )
    (asserts! (oracle-active tx-sender)                              ERR-NOT-ORACLE)
    (asserts! (is-eq (get status proposal) STATUS-EXECUTED)         ERR-PROPOSAL-NOT-EXEC)
    (asserts! (is-none (map-get? impact-reports { proposal-id: proposal-id })) ERR-REPORT-EXISTS)
    (asserts! (<= impact-score u100)                                 ERR-INVALID-SCORE)
    (map-set impact-reports { proposal-id: proposal-id }
      {
        oracle:                tx-sender,
        impact-score:          impact-score,
        beneficiaries-reached: beneficiaries-reached,
        report-summary:        report-summary,
        submitted-at:          stacks-block-height
      }
    )
    (map-set oracle-reporters { oracle: tx-sender }
      (merge reporter { reports-submitted: (+ (get reports-submitted reporter) u1) })
    )
    (ok true)
  )
)

;; ============================================================
;; READ-ONLY FUNCTIONS
;; ============================================================

;; Retrieve full donor profile
(define-read-only (get-donor (addr principal))
  (map-get? donors { donor: addr })
)

;; Retrieve full proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

;; Retrieve a specific vote record
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Retrieve oracle metadata
(define-read-only (get-oracle-info (oracle principal))
  (map-get? oracle-reporters { oracle: oracle })
)

;; Retrieve the impact report for a completed proposal
(define-read-only (get-impact-report (proposal-id uint))
  (map-get? impact-reports { proposal-id: proposal-id })
)

;; Get the current voting weight of any address (0 if not a donor)
(define-read-only (get-voting-power (addr principal))
  (match (map-get? donors { donor: addr })
    donor (get vote-weight donor)
    u0
  )
)

;; Aggregate DAO health statistics
(define-read-only (get-dao-stats)
  {
    total-donated:     (var-get total-donated),
    total-distributed: (var-get total-distributed),
    total-vote-weight: (var-get total-vote-weight),
    proposal-count:    (var-get proposal-count),
    donor-count:       (var-get donor-count),
    treasury-balance:  (stx-get-balance (as-contract tx-sender))
  }
)

;; Preview whether a proposal would currently pass given live tally
(define-read-only (check-proposal-outcome (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal
    (let (
      (vf (get votes-for proposal))
      (va (get votes-against proposal))
    )
      (ok {
        quorum-reached: (quorum-reached vf va),
        vote-passed:    (vote-passed vf va),
        votes-for:      vf,
        votes-against:  va,
        total-votes:    (+ vf va)
      })
    )
    ERR-PROPOSAL-NOT-FOUND
  )
)

;; Check whether an address holds active oracle authorization
(define-read-only (is-oracle (addr principal))
  (oracle-active addr)
)

;; Get total number of proposals created
(define-read-only (get-proposal-count)
  (var-get proposal-count)
)

;; Get current STX treasury balance
(define-read-only (get-treasury-balance)
  (stx-get-balance (as-contract tx-sender))
)

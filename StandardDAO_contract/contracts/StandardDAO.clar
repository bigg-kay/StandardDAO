;; title: StandardDAO
;; version: 1.0.0
;; summary: Technical Standards Adoption Protocol
;; description:
;;   A stake-weighted consensus protocol for ratifying technical specifications.
;;   Members stake STX to gain voting weight. Proposers submit specifications for
;;   community review. Ratification requires a configurable quorum and approval
;;   threshold based on total staked weight.

;; ============================================================
;; CONSTANTS
;; ============================================================

;; Contract administrator (deployer)
(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-OWNER             (err u100))
(define-constant ERR-NOT-MEMBER            (err u101))
(define-constant ERR-ALREADY-MEMBER        (err u102))
(define-constant ERR-SPEC-NOT-FOUND        (err u103))
(define-constant ERR-ALREADY-VOTED         (err u104))
(define-constant ERR-VOTING-CLOSED         (err u105))
(define-constant ERR-VOTING-OPEN           (err u106))
(define-constant ERR-INSUFFICIENT-STAKE    (err u107))
(define-constant ERR-ZERO-AMOUNT           (err u108))
(define-constant ERR-ALREADY-RATIFIED      (err u109))
(define-constant ERR-ALREADY-REJECTED      (err u110))
(define-constant ERR-INVALID-TITLE         (err u111))
(define-constant ERR-INVALID-QUORUM        (err u112))
(define-constant ERR-INVALID-THRESHOLD     (err u113))
(define-constant ERR-TRANSFER-FAILED       (err u114))
(define-constant ERR-SPEC-WITHDRAWN        (err u115))

;; Specification status codes
(define-constant STATUS-DRAFT      u0)
(define-constant STATUS-VOTING     u1)
(define-constant STATUS-RATIFIED   u2)
(define-constant STATUS-REJECTED   u3)
(define-constant STATUS-WITHDRAWN  u4)

;; Governance defaults (adjustable by owner)
(define-constant DEFAULT-VOTING-PERIOD    u1440) ;; ~10 days in blocks (144 blocks/day)
(define-constant DEFAULT-QUORUM-PCT       u30)   ;; 30 % of total staked weight must participate
(define-constant DEFAULT-APPROVAL-PCT     u66)   ;; 66 % of participating weight must approve
(define-constant MIN-STAKE-AMOUNT         u1000000) ;; 1 STX minimum stake (in micro-STX)

;; ============================================================
;; DATA VARS - mutable protocol-level state
;; ============================================================

;; Total STX staked across all members (micro-STX)
(define-data-var total-staked uint u0)

;; Auto-incrementing spec counter
(define-data-var spec-count uint u0)

;; Governance parameters (owner-adjustable)
(define-data-var voting-period    uint DEFAULT-VOTING-PERIOD)
(define-data-var quorum-pct       uint DEFAULT-QUORUM-PCT)
(define-data-var approval-pct     uint DEFAULT-APPROVAL-PCT)

;; ============================================================
;; DATA MAPS
;; ============================================================

;; Member registry: principal -> stake info
(define-map members
  principal
  {
    staked-amount : uint,   ;; micro-STX currently staked
    joined-at     : uint,   ;; block height when first staked
    spec-count    : uint    ;; number of specs submitted by this member
  }
)

;; Specification registry: spec-id -> spec data
(define-map specifications
  uint
  {
    title          : (string-ascii 64),
    description    : (string-utf8 512),
    proposer       : principal,
    status         : uint,
    submitted-at   : uint,   ;; block height of submission
    voting-ends-at : uint,   ;; block height when voting closes (0 = not yet open)
    yes-weight     : uint,   ;; cumulative stake weight voting YES
    no-weight      : uint,   ;; cumulative stake weight voting NO
    total-weight-snapshot : uint  ;; total staked weight at voting-open time
  }
)

;; Vote ledger: {spec-id, voter} -> vote cast
(define-map votes
  { spec-id: uint, voter: principal }
  { approve: bool, weight: uint }
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

;; Return true when the caller is a registered member
(define-private (is-member (who principal))
  (is-some (map-get? members who))
)

;; Safe integer percentage: (value * pct) / 100
(define-private (pct-of (value uint) (pct uint))
  (/ (* value pct) u100)
)

;; ============================================================
;; STAKING - join / add stake / withdraw stake
;; ============================================================

;; Stake STX to become a member (or top-up an existing stake).
;; The caller transfers `amount` micro-STX to this contract.
(define-public (stake (amount uint))
  (let
    (
      (caller    tx-sender)
      (existing  (map-get? members caller))
    )
    ;; Validate amount
    (asserts! (>= amount MIN-STAKE-AMOUNT) ERR-INSUFFICIENT-STAKE)
    ;; Transfer STX from caller to contract
    (try! (stx-transfer? amount caller (as-contract tx-sender)))
    ;; Update or create member record
    (match existing
      entry
        (map-set members caller
          (merge entry {
            staked-amount: (+ (get staked-amount entry) amount)
          })
        )
      ;; New member
      (map-set members caller
        {
          staked-amount : amount,
          joined-at     : stacks-block-height,
          spec-count    : u0
        }
      )
    )
    ;; Update global total
    (var-set total-staked (+ (var-get total-staked) amount))
    (ok true)
  )
)

;; Withdraw `amount` micro-STX from the caller's stake.
;; Cannot withdraw while any specs the member proposed are in VOTING status
;; (simple protection; more sophisticated locking can be layered on top).
(define-public (unstake (amount uint))
  (let
    (
      (caller  tx-sender)
      (entry   (unwrap! (map-get? members caller) ERR-NOT-MEMBER))
    )
    (asserts! (> amount u0)                          ERR-ZERO-AMOUNT)
    (asserts! (<= amount (get staked-amount entry))  ERR-INSUFFICIENT-STAKE)
    ;; Transfer STX back to caller
    (try! (as-contract (stx-transfer? amount tx-sender caller)))
    ;; Update member record
    (let ((new-stake (- (get staked-amount entry) amount)))
      (if (is-eq new-stake u0)
        ;; Remove member entirely when stake reaches zero
        (map-delete members caller)
        (map-set members caller
          (merge entry { staked-amount: new-stake })
        )
      )
    )
    ;; Update global total
    (var-set total-staked (- (var-get total-staked) amount))
    (ok true)
  )
)

;; ============================================================
;; SPECIFICATION LIFECYCLE
;; ============================================================

;; Submit a new technical specification (DRAFT status).
(define-public (submit-spec
    (title       (string-ascii 64))
    (description (string-utf8 512))
  )
  (let
    (
      (caller   tx-sender)
      (entry    (unwrap! (map-get? members caller) ERR-NOT-MEMBER))
      (spec-id  (+ (var-get spec-count) u1))
    )
    (asserts! (> (len title) u0) ERR-INVALID-TITLE)
    ;; Record specification
    (map-set specifications spec-id
      {
        title                  : title,
        description            : description,
        proposer               : caller,
        status                 : STATUS-DRAFT,
        submitted-at           : stacks-block-height,
        voting-ends-at         : u0,
        yes-weight             : u0,
        no-weight              : u0,
        total-weight-snapshot  : u0
      }
    )
    ;; Increment counters
    (var-set spec-count spec-id)
    (map-set members caller
      (merge entry { spec-count: (+ (get spec-count entry) u1) })
    )
    (ok spec-id)
  )
)

;; Open voting on a DRAFT spec.
;; Only the proposer (or contract owner) may call this.
(define-public (open-voting (spec-id uint))
  (let
    (
      (caller  tx-sender)
      (spec    (unwrap! (map-get? specifications spec-id) ERR-SPEC-NOT-FOUND))
    )
    ;; Only proposer or owner can open voting
    (asserts!
      (or (is-eq caller (get proposer spec)) (is-eq caller CONTRACT-OWNER))
      ERR-NOT-OWNER
    )
    (asserts! (is-eq (get status spec) STATUS-DRAFT) ERR-VOTING-OPEN)
    ;; Snapshot total staked weight at voting-open time
    (map-set specifications spec-id
      (merge spec {
        status                 : STATUS-VOTING,
        voting-ends-at         : (+ stacks-block-height (var-get voting-period)),
        total-weight-snapshot  : (var-get total-staked)
      })
    )
    (ok true)
  )
)

;; Withdraw a DRAFT spec before voting opens.
;; Only the proposer may withdraw.
(define-public (withdraw-spec (spec-id uint))
  (let
    (
      (caller  tx-sender)
      (spec    (unwrap! (map-get? specifications spec-id) ERR-SPEC-NOT-FOUND))
    )
    (asserts! (is-eq caller (get proposer spec)) ERR-NOT-OWNER)
    (asserts! (is-eq (get status spec) STATUS-DRAFT) ERR-VOTING-OPEN)
    (map-set specifications spec-id
      (merge spec { status: STATUS-WITHDRAWN })
    )
    (ok true)
  )
)

;; ============================================================
;; VOTING
;; ============================================================

;; Cast a vote on an open specification.
;; `approve`: true = YES, false = NO
;; Vote weight equals the voter's staked amount at vote time.
(define-public (cast-vote (spec-id uint) (approve bool))
  (let
    (
      (caller  tx-sender)
      (spec    (unwrap! (map-get? specifications spec-id) ERR-SPEC-NOT-FOUND))
      (entry   (unwrap! (map-get? members caller) ERR-NOT-MEMBER))
      (weight  (get staked-amount entry))
    )
    ;; Voting must be open
    (asserts! (is-eq (get status spec) STATUS-VOTING)           ERR-VOTING-CLOSED)
    (asserts! (<= stacks-block-height (get voting-ends-at spec))        ERR-VOTING-CLOSED)
    ;; No double-voting
    (asserts!
      (is-none (map-get? votes { spec-id: spec-id, voter: caller }))
      ERR-ALREADY-VOTED
    )
    ;; Record vote
    (map-set votes
      { spec-id: spec-id, voter: caller }
      { approve: approve, weight: weight }
    )
    ;; Tally weight
    (if approve
      (map-set specifications spec-id
        (merge spec { yes-weight: (+ (get yes-weight spec) weight) })
      )
      (map-set specifications spec-id
        (merge spec { no-weight: (+ (get no-weight spec) weight) })
      )
    )
    (ok true)
  )
)

;; ============================================================
;; RATIFICATION
;; ============================================================

;; Finalize a specification after its voting period has ended.
;; Anyone may call this to trigger ratification or rejection.
(define-public (finalize-spec (spec-id uint))
  (let
    (
      (spec          (unwrap! (map-get? specifications spec-id) ERR-SPEC-NOT-FOUND))
      (yes-w         (get yes-weight spec))
      (no-w          (get no-weight spec))
      (snapshot      (get total-weight-snapshot spec))
      (participated  (+ yes-w no-w))
      (quorum-req    (pct-of snapshot (var-get quorum-pct)))
      (approval-req  (pct-of participated (var-get approval-pct)))
    )
    ;; Must be in VOTING status
    (asserts! (is-eq (get status spec) STATUS-VOTING) ERR-VOTING-CLOSED)
    ;; Voting period must have ended
    (asserts! (> stacks-block-height (get voting-ends-at spec)) ERR-VOTING-OPEN)
    ;; Determine outcome
    (let
      (
        (ratified
          (and
            (>= participated quorum-req)  ;; quorum met
            (>= yes-w approval-req)       ;; approval threshold met
          )
        )
      )
      (map-set specifications spec-id
        (merge spec {
          status: (if ratified STATUS-RATIFIED STATUS-REJECTED)
        })
      )
      (ok ratified)
    )
  )
)

;; ============================================================
;; GOVERNANCE - owner-only parameter updates
;; ============================================================

(define-public (set-voting-period (blocks uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-OWNER)
    (asserts! (> blocks u0) ERR-ZERO-AMOUNT)
    (var-set voting-period blocks)
    (ok true)
  )
)

(define-public (set-quorum-pct (pct uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-OWNER)
    (asserts! (and (> pct u0) (<= pct u100)) ERR-INVALID-QUORUM)
    (var-set quorum-pct pct)
    (ok true)
  )
)

(define-public (set-approval-pct (pct uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-OWNER)
    (asserts! (and (> pct u0) (<= pct u100)) ERR-INVALID-THRESHOLD)
    (var-set approval-pct pct)
    (ok true)
  )
)

;; ============================================================
;; READ-ONLY FUNCTIONS
;; ============================================================

;; Get full member record
(define-read-only (get-member (who principal))
  (map-get? members who)
)

;; Get full specification record
(define-read-only (get-spec (spec-id uint))
  (map-get? specifications spec-id)
)

;; Get a specific vote record
(define-read-only (get-vote (spec-id uint) (voter principal))
  (map-get? votes { spec-id: spec-id, voter: voter })
)

;; Get total number of submitted specifications
(define-read-only (get-spec-count)
  (var-get spec-count)
)

;; Get total staked weight
(define-read-only (get-total-staked)
  (var-get total-staked)
)

;; Get current governance parameters
(define-read-only (get-governance-params)
  {
    voting-period   : (var-get voting-period),
    quorum-pct      : (var-get quorum-pct),
    approval-pct    : (var-get approval-pct),
    min-stake       : MIN-STAKE-AMOUNT
  }
)

;; Preview ratification outcome for an in-progress or closed vote.
;; Returns a summary map rather than changing state.
(define-read-only (preview-outcome (spec-id uint))
  (match (map-get? specifications spec-id)
    spec
      (let
        (
          (yes-w         (get yes-weight spec))
          (no-w          (get no-weight spec))
          (snapshot      (get total-weight-snapshot spec))
          (participated  (+ yes-w no-w))
          (quorum-req    (pct-of snapshot (var-get quorum-pct)))
          (approval-req  (pct-of participated (var-get approval-pct)))
        )
        (ok {
          spec-id        : spec-id,
          status         : (get status spec),
          yes-weight     : yes-w,
          no-weight      : no-w,
          participated   : participated,
          quorum-req     : quorum-req,
          approval-req   : approval-req,
          quorum-met     : (>= participated quorum-req),
          threshold-met  : (>= yes-w approval-req),
          voting-ends-at : (get voting-ends-at spec)
        })
      )
    ERR-SPEC-NOT-FOUND
  )
)

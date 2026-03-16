;; Academic Research Funding DAO
;; A milestone-based funding platform for academic research projects

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-already-voted (err u104))
(define-constant err-proposal-not-active (err u105))
(define-constant err-milestone-not-pending (err u106))
(define-constant err-insufficient-funds (err u107))
(define-constant err-invalid-milestone (err u108))
(define-constant err-already-approved (err u109))
(define-constant err-not-researcher (err u110))
(define-constant err-milestone-incomplete (err u111))
(define-constant err-invalid-status (err u112))

;; Proposal status values
(define-constant status-pending u0)
(define-constant status-active u1)
(define-constant status-completed u2)
(define-constant status-rejected u3)

;; Milestone status values
(define-constant milestone-pending u0)
(define-constant milestone-in-progress u1)
(define-constant milestone-submitted u2)
(define-constant milestone-verified u3)
(define-constant milestone-paid u4)

;; Data Variables
(define-data-var proposal-nonce uint u0)
(define-data-var milestone-nonce uint u0)
(define-data-var treasury-balance uint u0)
(define-data-var min-approval-votes uint u3)
(define-data-var min-verification-votes uint u2)

;; Data Maps

;; Store proposal details
(define-map proposals
  uint
  {
    researcher: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    total-amount: uint,
    status: uint,
    approval-votes: uint,
    rejection-votes: uint,
    milestone-count: uint,
    completed-milestones: uint,
    created-at: uint
  }
)

;; Store milestone details
(define-map milestones
  uint
  {
    proposal-id: uint,
    milestone-index: uint,
    description: (string-ascii 300),
    funding-amount: uint,
    status: uint,
    verification-votes: uint,
    rejection-votes: uint,
    deliverable: (string-ascii 200)
  }
)

;; Track votes on proposals
(define-map proposal-votes
  { proposal-id: uint, voter: principal }
  { approved: bool }
)

;; Track votes on milestone verification
(define-map milestone-votes
  { milestone-id: uint, voter: principal }
  { verified: bool }
)

;; Store voter information and voting power
(define-map voters
  principal
  { voting-power: uint, active: bool }
)

;; Track allocated funds per proposal
(define-map proposal-allocations
  uint
  { allocated-amount: uint, remaining-amount: uint }
)

;; Read-only functions

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (get-milestone (milestone-id uint))
  (map-get? milestones milestone-id)
)

(define-read-only (get-treasury-balance)
  (ok (var-get treasury-balance))
)

(define-read-only (get-voter-info (voter principal))
  (map-get? voters voter)
)

(define-read-only (get-proposal-allocation (proposal-id uint))
  (map-get? proposal-allocations proposal-id)
)

(define-read-only (has-voted-on-proposal (proposal-id uint) (voter principal))
  (is-some (map-get? proposal-votes { proposal-id: proposal-id, voter: voter }))
)

(define-read-only (has-voted-on-milestone (milestone-id uint) (voter principal))
  (is-some (map-get? milestone-votes { milestone-id: milestone-id, voter: voter }))
)

(define-read-only (get-proposal-vote (proposal-id uint) (voter principal))
  (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-milestone-vote (milestone-id uint) (voter principal))
  (map-get? milestone-votes { milestone-id: milestone-id, voter: voter })
)

(define-read-only (get-next-proposal-id)
  (ok (var-get proposal-nonce))
)

(define-read-only (get-next-milestone-id)
  (ok (var-get milestone-nonce))
)

;; Public functions

;; Add funds to the DAO treasury
(define-public (contribute-to-treasury (amount uint))
  (begin
    (asserts! (> amount u0) err-invalid-amount)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (ok true)
  )
)

;; Register or update a voter
(define-public (register-voter (voter principal) (voting-power uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set voters voter { voting-power: voting-power, active: true }))
  )
)

;; Deactivate a voter
(define-public (deactivate-voter (voter principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (match (map-get? voters voter)
      voter-data (ok (map-set voters voter (merge voter-data { active: false })))
      err-not-found
    )
  )
)

;; Submit a research proposal
(define-public (submit-proposal 
  (title (string-ascii 100))
  (description (string-ascii 500))
  (total-amount uint)
  (milestone-count uint))
  (let
    (
      (proposal-id (var-get proposal-nonce))
    )
    (asserts! (> total-amount u0) err-invalid-amount)
    (asserts! (> milestone-count u0) err-invalid-milestone)
    (map-set proposals proposal-id {
      researcher: tx-sender,
      title: title,
      description: description,
      total-amount: total-amount,
      status: status-pending,
      approval-votes: u0,
      rejection-votes: u0,
      milestone-count: milestone-count,
      completed-milestones: u0,
      created-at: stacks-block-height
    })
    (var-set proposal-nonce (+ proposal-id u1))
    (ok proposal-id)
  )
)

;; Add a milestone to a proposal
(define-public (add-milestone
  (proposal-id uint)
  (milestone-index uint)
  (description (string-ascii 300))
  (funding-amount uint)
  (deliverable (string-ascii 200)))
  (let
    (
      (milestone-id (var-get milestone-nonce))
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get researcher proposal)) err-not-researcher)
    (asserts! (is-eq (get status proposal) status-pending) err-invalid-status)
    (asserts! (> funding-amount u0) err-invalid-amount)
    (map-set milestones milestone-id {
      proposal-id: proposal-id,
      milestone-index: milestone-index,
      description: description,
      funding-amount: funding-amount,
      status: milestone-pending,
      verification-votes: u0,
      rejection-votes: u0,
      deliverable: deliverable
    })
    (var-set milestone-nonce (+ milestone-id u1))
    (ok milestone-id)
  )
)

;; Vote on a proposal
(define-public (vote-on-proposal (proposal-id uint) (approve bool))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
      (voter-info (unwrap! (map-get? voters tx-sender) err-unauthorized))
      (voting-power (get voting-power voter-info))
    )
    (asserts! (get active voter-info) err-unauthorized)
    (asserts! (is-eq (get status proposal) status-pending) err-proposal-not-active)
    (asserts! (is-none (map-get? proposal-votes { proposal-id: proposal-id, voter: tx-sender })) err-already-voted)
    
    (map-set proposal-votes { proposal-id: proposal-id, voter: tx-sender } { approved: approve })
    
    (if approve
      (map-set proposals proposal-id (merge proposal { approval-votes: (+ (get approval-votes proposal) voting-power) }))
      (map-set proposals proposal-id (merge proposal { rejection-votes: (+ (get rejection-votes proposal) voting-power) }))
    )
    (ok true)
  )
)

;; Finalize proposal voting and activate if approved
(define-public (finalize-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
      (min-votes (var-get min-approval-votes))
    )
    (asserts! (is-eq (get status proposal) status-pending) err-invalid-status)
    (asserts! (>= (get approval-votes proposal) min-votes) err-proposal-not-active)
    (asserts! (<= (get total-amount proposal) (var-get treasury-balance)) err-insufficient-funds)
    
    (map-set proposals proposal-id (merge proposal { status: status-active }))
    (map-set proposal-allocations proposal-id {
      allocated-amount: (get total-amount proposal),
      remaining-amount: (get total-amount proposal)
    })
    (var-set treasury-balance (- (var-get treasury-balance) (get total-amount proposal)))
    (ok true)
  )
)

;; Reject a proposal
(define-public (reject-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status proposal) status-pending) err-invalid-status)
    
    (map-set proposals proposal-id (merge proposal { status: status-rejected }))
    (ok true)
  )
)

;; Start working on a milestone
(define-public (start-milestone (milestone-id uint))
  (let
    (
      (milestone (unwrap! (map-get? milestones milestone-id) err-not-found))
      (proposal (unwrap! (map-get? proposals (get proposal-id milestone)) err-not-found))
    )
    (asserts! (is-eq tx-sender (get researcher proposal)) err-not-researcher)
    (asserts! (is-eq (get status proposal) status-active) err-proposal-not-active)
    (asserts! (is-eq (get status milestone) milestone-pending) err-invalid-status)
    
    (map-set milestones milestone-id (merge milestone { status: milestone-in-progress }))
    (ok true)
  )
)

;; Submit milestone for verification
(define-public (submit-milestone (milestone-id uint))
  (let
    (
      (milestone (unwrap! (map-get? milestones milestone-id) err-not-found))
      (proposal (unwrap! (map-get? proposals (get proposal-id milestone)) err-not-found))
    )
    (asserts! (is-eq tx-sender (get researcher proposal)) err-not-researcher)
    (asserts! (is-eq (get status milestone) milestone-in-progress) err-invalid-status)
    
    (map-set milestones milestone-id (merge milestone { status: milestone-submitted }))
    (ok true)
  )
)

;; Vote on milestone verification
(define-public (verify-milestone (milestone-id uint) (approve bool))
  (let
    (
      (milestone (unwrap! (map-get? milestones milestone-id) err-not-found))
      (voter-info (unwrap! (map-get? voters tx-sender) err-unauthorized))
      (voting-power (get voting-power voter-info))
    )
    (asserts! (get active voter-info) err-unauthorized)
    (asserts! (is-eq (get status milestone) milestone-submitted) err-milestone-not-pending)
    (asserts! (is-none (map-get? milestone-votes { milestone-id: milestone-id, voter: tx-sender })) err-already-voted)
    
    (map-set milestone-votes { milestone-id: milestone-id, voter: tx-sender } { verified: approve })
    
    (if approve
      (map-set milestones milestone-id (merge milestone { verification-votes: (+ (get verification-votes milestone) voting-power) }))
      (map-set milestones milestone-id (merge milestone { rejection-votes: (+ (get rejection-votes milestone) voting-power) }))
    )
    (ok true)
  )
)

;; Finalize milestone and release funds
(define-public (finalize-milestone (milestone-id uint))
  (let
    (
      (milestone (unwrap! (map-get? milestones milestone-id) err-not-found))
      (proposal (unwrap! (map-get? proposals (get proposal-id milestone)) err-not-found))
      (allocation (unwrap! (map-get? proposal-allocations (get proposal-id milestone)) err-not-found))
      (min-votes (var-get min-verification-votes))
      (funding-amount (get funding-amount milestone))
    )
    (asserts! (is-eq (get status milestone) milestone-submitted) err-invalid-status)
    (asserts! (>= (get verification-votes milestone) min-votes) err-milestone-incomplete)
    (asserts! (<= funding-amount (get remaining-amount allocation)) err-insufficient-funds)
    
    (try! (as-contract (stx-transfer? funding-amount tx-sender (get researcher proposal))))
    
    (map-set milestones milestone-id (merge milestone { status: milestone-paid }))
    (map-set proposal-allocations (get proposal-id milestone) 
      (merge allocation { remaining-amount: (- (get remaining-amount allocation) funding-amount) }))
    
    (let
      (
        (updated-proposal (merge proposal { completed-milestones: (+ (get completed-milestones proposal) u1) }))
      )
      (map-set proposals (get proposal-id milestone) updated-proposal)
      
      (if (is-eq (get completed-milestones updated-proposal) (get milestone-count updated-proposal))
        (map-set proposals (get proposal-id milestone) (merge updated-proposal { status: status-completed }))
        true
      )
    )
    (ok true)
  )
)

;; Update minimum approval votes required
(define-public (set-min-approval-votes (new-min uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set min-approval-votes new-min)
    (ok true)
  )
)

;; Update minimum verification votes required
(define-public (set-min-verification-votes (new-min uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set min-verification-votes new-min)
    (ok true)
  )
)

;; Emergency withdrawal (owner only)
(define-public (emergency-withdraw (amount uint) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= amount (var-get treasury-balance)) err-insufficient-funds)
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (var-set treasury-balance (- (var-get treasury-balance) amount))
    (ok true)
  )
)

;; title: research-funding
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;


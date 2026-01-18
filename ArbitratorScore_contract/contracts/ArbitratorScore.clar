;; title: ArbitratorScore
;; version: 1.0.0
;; summary: Arbitrator reputation oracle for blockchain arbitration
;; description: Tracks dispute resolution impartiality, precedent consistency,
;;              and party satisfaction across blockchain arbitration cases.

;; ============================================
;; CONSTANTS
;; ============================================

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ARBITRATOR-NOT-FOUND (err u101))
(define-constant ERR-CASE-NOT-FOUND (err u102))
(define-constant ERR-CASE-ALREADY-EXISTS (err u103))
(define-constant ERR-CASE-NOT-RESOLVED (err u104))
(define-constant ERR-CASE-ALREADY-RESOLVED (err u105))
(define-constant ERR-INVALID-RATING (err u106))
(define-constant ERR-ALREADY-RATED (err u107))
(define-constant ERR-NOT-PARTY (err u108))
(define-constant ERR-ARBITRATOR-ALREADY-EXISTS (err u109))
(define-constant ERR-INVALID-PRECEDENT (err u110))

;; Score boundaries (0-100 scale)
(define-constant MAX-SCORE u100)
(define-constant MIN-SCORE u0)

;; Rating boundaries (1-5 scale)
(define-constant MAX-RATING u5)
(define-constant MIN-RATING u1)

;; ============================================
;; DATA VARIABLES
;; ============================================

;; Counter for case IDs
(define-data-var case-id-nonce uint u0)

;; Counter for total registered arbitrators
(define-data-var total-arbitrators uint u0)

;; Counter for total cases
(define-data-var total-cases uint u0)

;; ============================================
;; DATA MAPS
;; ============================================

;; Arbitrator profile and scores
(define-map arbitrators
  { arbitrator: principal }
  {
    registered-at: uint,
    total-cases: uint,
    resolved-cases: uint,
    impartiality-score: uint,       ;; 0-100 scale
    precedent-consistency-score: uint, ;; 0-100 scale
    satisfaction-score: uint,       ;; 0-100 scale
    overall-score: uint,            ;; Weighted average
    is-active: bool
  }
)

;; Authorized evaluators who can rate arbitrators
(define-map authorized-evaluators
  { evaluator: principal }
  { authorized: bool }
)

;; Case information
(define-map cases
  { case-id: uint }
  {
    arbitrator: principal,
    party-a: principal,
    party-b: principal,
    case-type: (string-ascii 50),
    precedent-reference: (optional uint),  ;; Reference to similar past case
    created-at: uint,
    resolved-at: (optional uint),
    outcome: (optional (string-ascii 20)), ;; "party-a", "party-b", "split", "dismissed"
    is-resolved: bool
  }
)

;; Party satisfaction ratings for cases
(define-map case-ratings
  { case-id: uint, rater: principal }
  {
    satisfaction-rating: uint,  ;; 1-5 scale
    impartiality-rating: uint,  ;; 1-5 scale
    rated-at: uint
  }
)

;; Precedent tracking for consistency scoring
(define-map precedent-outcomes
  { case-type: (string-ascii 50), outcome: (string-ascii 20) }
  { count: uint }
)

;; Track if a party has rated a specific case
(define-map has-rated
  { case-id: uint, party: principal }
  { rated: bool }
)

;; ============================================
;; PRIVATE FUNCTIONS
;; ============================================

;; Check if caller is contract owner
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

;; Check if caller is authorized evaluator
(define-private (is-authorized-evaluator (evaluator principal))
  (default-to false (get authorized (map-get? authorized-evaluators { evaluator: evaluator })))
)

;; Calculate weighted overall score
(define-private (calculate-overall-score (impartiality uint) (consistency uint) (satisfaction uint))
  (/ (+ (* impartiality u40) (* consistency u30) (* satisfaction u30)) u100)
)

;; Convert 1-5 rating to 0-100 score
(define-private (rating-to-score (rating uint))
  (* (- rating u1) u25)
)

;; Update arbitrator scores after a new rating
(define-private (update-arbitrator-scores
    (arbitrator principal)
    (new-impartiality-rating uint)
    (new-satisfaction-rating uint))
  (match (map-get? arbitrators { arbitrator: arbitrator })
    arb-data
    (let (
      (current-cases (get resolved-cases arb-data))
      (new-resolved-cases (+ current-cases u1))
      (old-impartiality (get impartiality-score arb-data))
      (old-satisfaction (get satisfaction-score arb-data))
      (new-impartiality-score (rating-to-score new-impartiality-rating))
      (new-satisfaction-score (rating-to-score new-satisfaction-rating))
      ;; Calculate running average
      (updated-impartiality (/ (+ (* old-impartiality current-cases) new-impartiality-score) new-resolved-cases))
      (updated-satisfaction (/ (+ (* old-satisfaction current-cases) new-satisfaction-score) new-resolved-cases))
      (consistency (get precedent-consistency-score arb-data))
      (new-overall (calculate-overall-score updated-impartiality consistency updated-satisfaction))
    )
      (map-set arbitrators
        { arbitrator: arbitrator }
        (merge arb-data {
          impartiality-score: updated-impartiality,
          satisfaction-score: updated-satisfaction,
          overall-score: new-overall
        })
      )
      true
    )
    false
  )
)

;; ============================================
;; PUBLIC FUNCTIONS
;; ============================================

;; Register a new arbitrator
(define-public (register-arbitrator (arbitrator principal))
  (begin
    (asserts! (or (is-contract-owner) (is-eq tx-sender arbitrator)) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? arbitrators { arbitrator: arbitrator })) ERR-ARBITRATOR-ALREADY-EXISTS)
    (map-set arbitrators
      { arbitrator: arbitrator }
      {
        registered-at: stacks-block-height,
        total-cases: u0,
        resolved-cases: u0,
        impartiality-score: u50,      ;; Start at neutral
        precedent-consistency-score: u50,
        satisfaction-score: u50,
        overall-score: u50,
        is-active: true
      }
    )
    (var-set total-arbitrators (+ (var-get total-arbitrators) u1))
    (ok true)
  )
)

;; Authorize an evaluator
(define-public (authorize-evaluator (evaluator principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (map-set authorized-evaluators { evaluator: evaluator } { authorized: true })
    (ok true)
  )
)

;; Revoke evaluator authorization
(define-public (revoke-evaluator (evaluator principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (map-set authorized-evaluators { evaluator: evaluator } { authorized: false })
    (ok true)
  )
)

;; Create a new arbitration case
(define-public (create-case
    (arbitrator principal)
    (party-a principal)
    (party-b principal)
    (case-type (string-ascii 50))
    (precedent-ref (optional uint)))
  (let (
    (new-case-id (+ (var-get case-id-nonce) u1))
  )
    (asserts! (or (is-contract-owner) (is-authorized-evaluator tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? arbitrators { arbitrator: arbitrator })) ERR-ARBITRATOR-NOT-FOUND)
    ;; Validate precedent reference if provided
    (asserts! (or (is-none precedent-ref)
                  (is-some (map-get? cases { case-id: (default-to u0 precedent-ref) })))
              ERR-INVALID-PRECEDENT)

    (map-set cases
      { case-id: new-case-id }
      {
        arbitrator: arbitrator,
        party-a: party-a,
        party-b: party-b,
        case-type: case-type,
        precedent-reference: precedent-ref,
        created-at: stacks-block-height,
        resolved-at: none,
        outcome: none,
        is-resolved: false
      }
    )

    ;; Update arbitrator's total cases
    (match (map-get? arbitrators { arbitrator: arbitrator })
      arb-data
      (map-set arbitrators
        { arbitrator: arbitrator }
        (merge arb-data { total-cases: (+ (get total-cases arb-data) u1) })
      )
      false
    )

    (var-set case-id-nonce new-case-id)
    (var-set total-cases (+ (var-get total-cases) u1))
    (ok new-case-id)
  )
)

;; Resolve a case with outcome
(define-public (resolve-case (case-id uint) (outcome (string-ascii 20)))
  (match (map-get? cases { case-id: case-id })
    case-data
    (let (
      (arbitrator (get arbitrator case-data))
      (case-type (get case-type case-data))
      (precedent-ref (get precedent-reference case-data))
    )
      (asserts! (or (is-contract-owner)
                    (is-authorized-evaluator tx-sender)
                    (is-eq tx-sender arbitrator))
                ERR-NOT-AUTHORIZED)
      (asserts! (not (get is-resolved case-data)) ERR-CASE-ALREADY-RESOLVED)

      ;; Update case
      (map-set cases
        { case-id: case-id }
        (merge case-data {
          resolved-at: (some stacks-block-height),
          outcome: (some outcome),
          is-resolved: true
        })
      )

      ;; Update precedent tracking
      (match (map-get? precedent-outcomes { case-type: case-type, outcome: outcome })
        existing
        (map-set precedent-outcomes
          { case-type: case-type, outcome: outcome }
          { count: (+ (get count existing) u1) }
        )
        (map-set precedent-outcomes
          { case-type: case-type, outcome: outcome }
          { count: u1 }
        )
      )

      ;; Update arbitrator's resolved cases count
      (match (map-get? arbitrators { arbitrator: arbitrator })
        arb-data
        (map-set arbitrators
          { arbitrator: arbitrator }
          (merge arb-data { resolved-cases: (+ (get resolved-cases arb-data) u1) })
        )
        false
      )

      ;; Update precedent consistency if there was a reference case
      (match precedent-ref
        ref-id
        (match (map-get? cases { case-id: ref-id })
          ref-case
          (if (is-eq (get outcome ref-case) (some outcome))
            ;; Consistent with precedent - boost consistency score
            (match (map-get? arbitrators { arbitrator: arbitrator })
              arb
              (let (
                (current-consistency (get precedent-consistency-score arb))
                (new-consistency (if (< current-consistency u95) (+ current-consistency u5) u100))
              )
                (map-set arbitrators
                  { arbitrator: arbitrator }
                  (merge arb {
                    precedent-consistency-score: new-consistency,
                    overall-score: (calculate-overall-score
                      (get impartiality-score arb)
                      new-consistency
                      (get satisfaction-score arb))
                  })
                )
              )
              false
            )
            ;; Inconsistent with precedent - reduce consistency score
            (match (map-get? arbitrators { arbitrator: arbitrator })
              arb
              (let (
                (current-consistency (get precedent-consistency-score arb))
                (new-consistency (if (> current-consistency u5) (- current-consistency u5) u0))
              )
                (map-set arbitrators
                  { arbitrator: arbitrator }
                  (merge arb {
                    precedent-consistency-score: new-consistency,
                    overall-score: (calculate-overall-score
                      (get impartiality-score arb)
                      new-consistency
                      (get satisfaction-score arb))
                  })
                )
              )
              false
            )
          )
          false
        )
        true
      )

      (ok true)
    )
    ERR-CASE-NOT-FOUND
  )
)

;; Rate an arbitrator for a resolved case (by party involved)
(define-public (rate-case
    (case-id uint)
    (satisfaction-rating uint)
    (impartiality-rating uint))
  (match (map-get? cases { case-id: case-id })
    case-data
    (let (
      (party-a (get party-a case-data))
      (party-b (get party-b case-data))
      (arbitrator (get arbitrator case-data))
    )
      ;; Validations
      (asserts! (get is-resolved case-data) ERR-CASE-NOT-RESOLVED)
      (asserts! (or (is-eq tx-sender party-a) (is-eq tx-sender party-b)) ERR-NOT-PARTY)
      (asserts! (is-none (map-get? has-rated { case-id: case-id, party: tx-sender })) ERR-ALREADY-RATED)
      (asserts! (and (>= satisfaction-rating MIN-RATING) (<= satisfaction-rating MAX-RATING)) ERR-INVALID-RATING)
      (asserts! (and (>= impartiality-rating MIN-RATING) (<= impartiality-rating MAX-RATING)) ERR-INVALID-RATING)

      ;; Store the rating
      (map-set case-ratings
        { case-id: case-id, rater: tx-sender }
        {
          satisfaction-rating: satisfaction-rating,
          impartiality-rating: impartiality-rating,
          rated-at: stacks-block-height
        }
      )

      ;; Mark as rated
      (map-set has-rated { case-id: case-id, party: tx-sender } { rated: true })

      ;; Update arbitrator scores
      (update-arbitrator-scores arbitrator impartiality-rating satisfaction-rating)

      (ok true)
    )
    ERR-CASE-NOT-FOUND
  )
)

;; Deactivate an arbitrator
(define-public (deactivate-arbitrator (arbitrator principal))
  (begin
    (asserts! (or (is-contract-owner) (is-eq tx-sender arbitrator)) ERR-NOT-AUTHORIZED)
    (match (map-get? arbitrators { arbitrator: arbitrator })
      arb-data
      (begin
        (map-set arbitrators
          { arbitrator: arbitrator }
          (merge arb-data { is-active: false })
        )
        (ok true)
      )
      ERR-ARBITRATOR-NOT-FOUND
    )
  )
)

;; Reactivate an arbitrator
(define-public (reactivate-arbitrator (arbitrator principal))
  (begin
    (asserts! (or (is-contract-owner) (is-eq tx-sender arbitrator)) ERR-NOT-AUTHORIZED)
    (match (map-get? arbitrators { arbitrator: arbitrator })
      arb-data
      (begin
        (map-set arbitrators
          { arbitrator: arbitrator }
          (merge arb-data { is-active: true })
        )
        (ok true)
      )
      ERR-ARBITRATOR-NOT-FOUND
    )
  )
)

;; ============================================
;; READ-ONLY FUNCTIONS
;; ============================================

;; Get arbitrator profile and scores
(define-read-only (get-arbitrator (arbitrator principal))
  (map-get? arbitrators { arbitrator: arbitrator })
)

;; Get arbitrator's overall score
(define-read-only (get-arbitrator-score (arbitrator principal))
  (match (map-get? arbitrators { arbitrator: arbitrator })
    arb-data (some (get overall-score arb-data))
    none
  )
)

;; Get detailed scores for an arbitrator
(define-read-only (get-arbitrator-detailed-scores (arbitrator principal))
  (match (map-get? arbitrators { arbitrator: arbitrator })
    arb-data (some {
      impartiality: (get impartiality-score arb-data),
      precedent-consistency: (get precedent-consistency-score arb-data),
      satisfaction: (get satisfaction-score arb-data),
      overall: (get overall-score arb-data)
    })
    none
  )
)

;; Get case details
(define-read-only (get-case (case-id uint))
  (map-get? cases { case-id: case-id })
)

;; Get rating for a specific case by a party
(define-read-only (get-case-rating (case-id uint) (rater principal))
  (map-get? case-ratings { case-id: case-id, rater: rater })
)

;; Check if a party has rated a case
(define-read-only (has-party-rated (case-id uint) (party principal))
  (is-some (map-get? has-rated { case-id: case-id, party: party }))
)

;; Get total arbitrators count
(define-read-only (get-total-arbitrators)
  (var-get total-arbitrators)
)

;; Get total cases count
(define-read-only (get-total-cases)
  (var-get total-cases)
)

;; Get current case ID nonce
(define-read-only (get-current-case-id)
  (var-get case-id-nonce)
)

;; Check if someone is an authorized evaluator
(define-read-only (is-evaluator-authorized (evaluator principal))
  (is-authorized-evaluator evaluator)
)

;; Get precedent outcome count for a case type
(define-read-only (get-precedent-count (case-type (string-ascii 50)) (outcome (string-ascii 20)))
  (default-to u0 (get count (map-get? precedent-outcomes { case-type: case-type, outcome: outcome })))
)

;; Check if an arbitrator is active
(define-read-only (is-arbitrator-active (arbitrator principal))
  (match (map-get? arbitrators { arbitrator: arbitrator })
    arb-data (get is-active arb-data)
    false
  )
)

;; Get contract owner
(define-read-only (get-contract-owner)
  CONTRACT-OWNER
)

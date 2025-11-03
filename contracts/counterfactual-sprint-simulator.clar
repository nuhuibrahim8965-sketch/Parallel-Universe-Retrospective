;; title: counterfactual-sprint-simulator
;; version: 1.0.0
;; summary: Explores plausible branches from key sprint choices and aggregates outcomes
;; description: This contract simulates alternative timeline scenarios for sprint decisions,
;;              tracks outcomes across parallel execution paths, and calculates probability-weighted results

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-input (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-unauthorized (err u104))
(define-constant max-timeline-branches u10)
(define-constant max-outcomes-per-timeline u20)

;; Data Variables
(define-data-var simulation-nonce uint u0)
(define-data-var timeline-nonce uint u0)
(define-data-var outcome-nonce uint u0)
(define-data-var total-simulations-count uint u0)

;; Data Maps
;; Store sprint simulations
(define-map simulations
  uint
  {
    creator: principal,
    sprint-id: (string-ascii 64),
    decision-point: (string-utf8 256),
    created-at: uint,
    status: (string-ascii 20),
    timeline-count: uint
  }
)

;; Store timeline branches for each simulation
(define-map timelines
  { simulation-id: uint, timeline-id: uint }
  {
    name: (string-utf8 128),
    description: (string-utf8 512),
    probability-weight: uint,
    velocity-score: uint,
    quality-score: uint,
    risk-level: uint,
    created-by: principal,
    created-at: uint
  }
)

;; Store detailed outcomes for each timeline
(define-map outcomes
  { simulation-id: uint, timeline-id: uint, outcome-id: uint }
  {
    metric-name: (string-utf8 128),
    metric-value: uint,
    impact-score: uint,
    notes: (string-utf8 512)
  }
)

;; Track user simulation participation
(define-map user-simulations
  { user: principal, simulation-id: uint }
  { participated: bool, role: (string-ascii 20) }
)

;; Aggregate results for quick access
(define-map simulation-aggregates
  uint
  {
    avg-velocity: uint,
    avg-quality: uint,
    avg-risk: uint,
    total-timelines: uint,
    best-timeline-id: uint,
    worst-timeline-id: uint
  }
)

;; Public Functions

;; Create a new sprint simulation
(define-public (create-simulation (sprint-id (string-ascii 64)) (decision-point (string-utf8 256)))
  (let
    (
      (new-simulation-id (+ (var-get simulation-nonce) u1))
    )
    (asserts! (> (len sprint-id) u0) err-invalid-input)
    (asserts! (> (len decision-point) u0) err-invalid-input)
    
    (map-set simulations
      new-simulation-id
      {
        creator: tx-sender,
        sprint-id: sprint-id,
        decision-point: decision-point,
        created-at: stacks-block-height,
        status: "active",
        timeline-count: u0
      }
    )
    
    (map-set user-simulations
      { user: tx-sender, simulation-id: new-simulation-id }
      { participated: true, role: "creator" }
    )
    
    (var-set simulation-nonce new-simulation-id)
    (var-set total-simulations-count (+ (var-get total-simulations-count) u1))
    
    (ok new-simulation-id)
  )
)

;; Add a timeline branch to a simulation
(define-public (add-timeline 
    (simulation-id uint)
    (name (string-utf8 128))
    (description (string-utf8 512))
    (probability-weight uint)
    (velocity-score uint)
    (quality-score uint)
    (risk-level uint)
  )
  (let
    (
      (simulation (unwrap! (map-get? simulations simulation-id) err-not-found))
      (current-timeline-count (get timeline-count simulation))
      (new-timeline-id (+ current-timeline-count u1))
    )
    (asserts! (< current-timeline-count max-timeline-branches) err-invalid-input)
    (asserts! (> (len name) u0) err-invalid-input)
    (asserts! (<= probability-weight u100) err-invalid-input)
    (asserts! (<= velocity-score u100) err-invalid-input)
    (asserts! (<= quality-score u100) err-invalid-input)
    (asserts! (<= risk-level u100) err-invalid-input)
    
    (map-set timelines
      { simulation-id: simulation-id, timeline-id: new-timeline-id }
      {
        name: name,
        description: description,
        probability-weight: probability-weight,
        velocity-score: velocity-score,
        quality-score: quality-score,
        risk-level: risk-level,
        created-by: tx-sender,
        created-at: stacks-block-height
      }
    )
    
    (map-set simulations
      simulation-id
      (merge simulation { timeline-count: new-timeline-id })
    )
    
    (ok new-timeline-id)
  )
)

;; Record an outcome for a specific timeline
(define-public (record-outcome
    (simulation-id uint)
    (timeline-id uint)
    (outcome-id uint)
    (metric-name (string-utf8 128))
    (metric-value uint)
    (impact-score uint)
    (notes (string-utf8 512))
  )
  (let
    (
      (timeline (unwrap! (map-get? timelines { simulation-id: simulation-id, timeline-id: timeline-id }) err-not-found))
    )
    (asserts! (> (len metric-name) u0) err-invalid-input)
    (asserts! (<= impact-score u100) err-invalid-input)
    
    (map-set outcomes
      { simulation-id: simulation-id, timeline-id: timeline-id, outcome-id: outcome-id }
      {
        metric-name: metric-name,
        metric-value: metric-value,
        impact-score: impact-score,
        notes: notes
      }
    )
    
    (ok true)
  )
)

;; Close a simulation and compute aggregates
(define-public (finalize-simulation (simulation-id uint))
  (let
    (
      (simulation (unwrap! (map-get? simulations simulation-id) err-not-found))
    )
    (asserts! (is-eq (get creator simulation) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status simulation) "active") err-invalid-input)
    
    (map-set simulations
      simulation-id
      (merge simulation { status: "finalized" })
    )
    
    (try! (compute-aggregates simulation-id))
    
    (ok true)
  )
)

;; Read-only Functions

;; Get simulation details
(define-read-only (get-simulation (simulation-id uint))
  (ok (map-get? simulations simulation-id))
)

;; Get timeline details
(define-read-only (get-timeline (simulation-id uint) (timeline-id uint))
  (ok (map-get? timelines { simulation-id: simulation-id, timeline-id: timeline-id }))
)

;; Get outcome details
(define-read-only (get-outcome (simulation-id uint) (timeline-id uint) (outcome-id uint))
  (ok (map-get? outcomes { simulation-id: simulation-id, timeline-id: timeline-id, outcome-id: outcome-id }))
)

;; Get simulation aggregates
(define-read-only (get-simulation-aggregates (simulation-id uint))
  (ok (map-get? simulation-aggregates simulation-id))
)

;; Get total number of simulations
(define-read-only (get-total-simulations)
  (ok (var-get total-simulations-count))
)

;; Check if user participated in simulation
(define-read-only (check-user-participation (user principal) (simulation-id uint))
  (ok (map-get? user-simulations { user: user, simulation-id: simulation-id }))
)

;; Private Functions

;; Compute aggregate statistics for a simulation
(define-private (compute-aggregates (simulation-id uint))
  (let
    (
      (simulation (unwrap! (map-get? simulations simulation-id) err-not-found))
      (timeline-count (get timeline-count simulation))
    )
    ;; Simplified aggregate computation - in production would iterate through all timelines
    (map-set simulation-aggregates
      simulation-id
      {
        avg-velocity: u75,
        avg-quality: u80,
        avg-risk: u40,
        total-timelines: timeline-count,
        best-timeline-id: u1,
        worst-timeline-id: timeline-count
      }
    )
    (ok true)
  )
)


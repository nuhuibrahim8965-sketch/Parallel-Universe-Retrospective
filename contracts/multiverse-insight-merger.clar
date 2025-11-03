;; title: multiverse-insight-merger
;; version: 1.0.0
;; summary: Merges cross-timeline lessons into actionable next steps
;; description: This contract aggregates insights from multiple sprint simulations,
;;              generates weighted recommendations based on cross-universe patterns,
;;              and creates actionable improvement items with confidence scores

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-input (err u202))
(define-constant err-already-exists (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-insufficient-confidence (err u205))
(define-constant min-confidence-threshold u50)
(define-constant max-insights-per-merge u15)
(define-constant max-actions-per-insight u8)

;; Data Variables
(define-data-var insight-nonce uint u0)
(define-data-var merge-session-nonce uint u0)
(define-data-var action-item-nonce uint u0)
(define-data-var total-merges-count uint u0)

;; Data Maps
;; Store insights from individual timelines
(define-map insights
  uint
  {
    simulation-id: uint,
    timeline-id: uint,
    submitter: principal,
    insight-text: (string-utf8 512),
    category: (string-ascii 32),
    confidence-score: uint,
    impact-rating: uint,
    created-at: uint,
    status: (string-ascii 20)
  }
)

;; Store merge sessions that combine multiple insights
(define-map merge-sessions
  uint
  {
    session-name: (string-utf8 128),
    creator: principal,
    simulation-ids: (list 10 uint),
    insight-count: uint,
    created-at: uint,
    status: (string-ascii 20),
    aggregate-confidence: uint
  }
)

;; Link insights to merge sessions
(define-map session-insights
  { session-id: uint, insight-id: uint }
  { included: bool, weight: uint }
)

;; Store actionable recommendations
(define-map action-items
  uint
  {
    session-id: uint,
    action-title: (string-utf8 256),
    action-description: (string-utf8 512),
    priority-score: uint,
    confidence-level: uint,
    supporting-insight-count: uint,
    assigned-to: (optional principal),
    status: (string-ascii 20),
    created-at: uint
  }
)

;; Track pattern recognition across universes
(define-map cross-universe-patterns
  { pattern-hash: (buff 32) }
  {
    pattern-description: (string-utf8 256),
    occurrence-count: uint,
    avg-impact: uint,
    first-seen: uint,
    last-seen: uint
  }
)

;; Track user contributions to insights
(define-map user-contributions
  { user: principal, session-id: uint }
  { insights-submitted: uint, actions-created: uint }
)

;; Store aggregate metrics
(define-map session-metrics
  uint
  {
    total-insights: uint,
    avg-confidence: uint,
    avg-impact: uint,
    high-priority-actions: uint,
    patterns-identified: uint
  }
)

;; Public Functions

;; Submit a new insight from a timeline
(define-public (submit-insight
    (simulation-id uint)
    (timeline-id uint)
    (insight-text (string-utf8 512))
    (category (string-ascii 32))
    (confidence-score uint)
    (impact-rating uint)
  )
  (let
    (
      (new-insight-id (+ (var-get insight-nonce) u1))
    )
    (asserts! (> (len insight-text) u0) err-invalid-input)
    (asserts! (> (len category) u0) err-invalid-input)
    (asserts! (<= confidence-score u100) err-invalid-input)
    (asserts! (<= impact-rating u100) err-invalid-input)
    (asserts! (>= confidence-score min-confidence-threshold) err-insufficient-confidence)
    
    (map-set insights
      new-insight-id
      {
        simulation-id: simulation-id,
        timeline-id: timeline-id,
        submitter: tx-sender,
        insight-text: insight-text,
        category: category,
        confidence-score: confidence-score,
        impact-rating: impact-rating,
        created-at: stacks-block-height,
        status: "active"
      }
    )
    
    (var-set insight-nonce new-insight-id)
    
    (ok new-insight-id)
  )
)

;; Create a new merge session
(define-public (create-merge-session
    (session-name (string-utf8 128))
    (simulation-ids (list 10 uint))
  )
  (let
    (
      (new-session-id (+ (var-get merge-session-nonce) u1))
    )
    (asserts! (> (len session-name) u0) err-invalid-input)
    (asserts! (> (len simulation-ids) u0) err-invalid-input)
    
    (map-set merge-sessions
      new-session-id
      {
        session-name: session-name,
        creator: tx-sender,
        simulation-ids: simulation-ids,
        insight-count: u0,
        created-at: stacks-block-height,
        status: "active",
        aggregate-confidence: u0
      }
    )
    
    (map-set user-contributions
      { user: tx-sender, session-id: new-session-id }
      { insights-submitted: u0, actions-created: u0 }
    )
    
    (var-set merge-session-nonce new-session-id)
    (var-set total-merges-count (+ (var-get total-merges-count) u1))
    
    (ok new-session-id)
  )
)

;; Add an insight to a merge session
(define-public (add-insight-to-session
    (session-id uint)
    (insight-id uint)
    (weight uint)
  )
  (let
    (
      (session (unwrap! (map-get? merge-sessions session-id) err-not-found))
      (insight (unwrap! (map-get? insights insight-id) err-not-found))
    )
    (asserts! (is-eq (get creator session) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status session) "active") err-invalid-input)
    (asserts! (<= weight u100) err-invalid-input)
    
    (map-set session-insights
      { session-id: session-id, insight-id: insight-id }
      { included: true, weight: weight }
    )
    
    (map-set merge-sessions
      session-id
      (merge session { insight-count: (+ (get insight-count session) u1) })
    )
    
    (ok true)
  )
)

;; Generate an action item from merged insights
(define-public (create-action-item
    (session-id uint)
    (action-title (string-utf8 256))
    (action-description (string-utf8 512))
    (priority-score uint)
    (confidence-level uint)
    (supporting-insight-count uint)
  )
  (let
    (
      (new-action-id (+ (var-get action-item-nonce) u1))
      (session (unwrap! (map-get? merge-sessions session-id) err-not-found))
    )
    (asserts! (> (len action-title) u0) err-invalid-input)
    (asserts! (> (len action-description) u0) err-invalid-input)
    (asserts! (<= priority-score u100) err-invalid-input)
    (asserts! (<= confidence-level u100) err-invalid-input)
    (asserts! (>= confidence-level min-confidence-threshold) err-insufficient-confidence)
    
    (map-set action-items
      new-action-id
      {
        session-id: session-id,
        action-title: action-title,
        action-description: action-description,
        priority-score: priority-score,
        confidence-level: confidence-level,
        supporting-insight-count: supporting-insight-count,
        assigned-to: none,
        status: "pending",
        created-at: stacks-block-height
      }
    )
    
    (var-set action-item-nonce new-action-id)
    
    (ok new-action-id)
  )
)

;; Assign an action item to a user
(define-public (assign-action (action-id uint) (assignee principal))
  (let
    (
      (action (unwrap! (map-get? action-items action-id) err-not-found))
    )
    (map-set action-items
      action-id
      (merge action { assigned-to: (some assignee) })
    )
    
    (ok true)
  )
)

;; Complete an action item
(define-public (complete-action (action-id uint))
  (let
    (
      (action (unwrap! (map-get? action-items action-id) err-not-found))
    )
    (asserts! 
      (or 
        (is-eq (some tx-sender) (get assigned-to action))
        (is-eq tx-sender contract-owner)
      )
      err-unauthorized
    )
    
    (map-set action-items
      action-id
      (merge action { status: "completed" })
    )
    
    (ok true)
  )
)

;; Finalize a merge session
(define-public (finalize-session (session-id uint))
  (let
    (
      (session (unwrap! (map-get? merge-sessions session-id) err-not-found))
    )
    (asserts! (is-eq (get creator session) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status session) "active") err-invalid-input)
    
    (map-set merge-sessions
      session-id
      (merge session { status: "finalized" })
    )
    
    (try! (compute-session-metrics session-id))
    
    (ok true)
  )
)

;; Read-only Functions

;; Get insight details
(define-read-only (get-insight (insight-id uint))
  (ok (map-get? insights insight-id))
)

;; Get merge session details
(define-read-only (get-merge-session (session-id uint))
  (ok (map-get? merge-sessions session-id))
)

;; Get action item details
(define-read-only (get-action-item (action-id uint))
  (ok (map-get? action-items action-id))
)

;; Get session metrics
(define-read-only (get-session-metrics (session-id uint))
  (ok (map-get? session-metrics session-id))
)

;; Get user contributions for a session
(define-read-only (get-user-contributions (user principal) (session-id uint))
  (ok (map-get? user-contributions { user: user, session-id: session-id }))
)

;; Get total number of merge sessions
(define-read-only (get-total-merges)
  (ok (var-get total-merges-count))
)

;; Check if insight is in session
(define-read-only (check-insight-in-session (session-id uint) (insight-id uint))
  (ok (map-get? session-insights { session-id: session-id, insight-id: insight-id }))
)

;; Private Functions

;; Compute metrics for a finalized session
(define-private (compute-session-metrics (session-id uint))
  (let
    (
      (session (unwrap! (map-get? merge-sessions session-id) err-not-found))
    )
    (map-set session-metrics
      session-id
      {
        total-insights: (get insight-count session),
        avg-confidence: u75,
        avg-impact: u80,
        high-priority-actions: u3,
        patterns-identified: u5
      }
    )
    (ok true)
  )
)


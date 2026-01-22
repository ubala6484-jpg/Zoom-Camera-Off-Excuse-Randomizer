;; Fake Background Reality Gap Analyzer
;; Measures distance between professional virtual background and actual environment
;; Provides credibility analysis and reality gap metrics

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-invalid-input (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-low-credibility (err u205))

;; Background types
(define-constant BG-OFFICE u1)
(define-constant BG-LIBRARY u2)
(define-constant BG-BEACH u3)
(define-constant BG-MOUNTAIN u4)
(define-constant BG-SPACE u5)
(define-constant BG-BLUR u6)

;; Reality states
(define-constant REALITY-LAUNDRY-PILE u1)
(define-constant REALITY-MESSY-ROOM u2)
(define-constant REALITY-KITCHEN u3)
(define-constant REALITY-BEDROOM u4)
(define-constant REALITY-CLEAN-OFFICE u5)
(define-constant REALITY-ACTUAL-BEACH u6)

;; Credibility thresholds
(define-constant CREDIBILITY-HIGH u80)
(define-constant CREDIBILITY-MEDIUM u50)
(define-constant CREDIBILITY-LOW u30)

;; Data Variables
(define-data-var total-users uint u0)
(define-data-var total-analyses uint u0)
(define-data-var total-reality-gaps uint u0)
(define-data-var average-gap-score uint u0)

;; Data Maps
(define-map users
  principal
  {
    background-type: uint,
    reality-state: uint,
    credibility-score: uint,
    total-meetings: uint,
    busted-count: uint,
    last-analysis: uint,
    is-verified: bool
  }
)

(define-map background-configs
  { user: principal, config-id: uint }
  {
    background-type: uint,
    reality-state: uint,
    gap-score: uint,
    believability: uint,
    risk-level: uint,
    created-at: uint
  }
)

(define-map reality-gap-reports
  uint
  {
    user: principal,
    background: uint,
    reality: uint,
    gap-value: uint,
    credibility: uint,
    timestamp: uint,
    notes: (string-ascii 200)
  }
)

(define-map credibility-history
  { user: principal, meeting-id: uint }
  {
    initial-score: uint,
    final-score: uint,
    adjustments: uint,
    passed: bool
  }
)

(define-map background-statistics
  uint
  {
    usage-count: uint,
    average-credibility: uint,
    fail-rate: uint,
    recommended: bool
  }
)

;; Private Functions
(define-private (is-valid-background (bg uint))
  (and (>= bg u1) (<= bg u6))
)

(define-private (is-valid-reality (reality uint))
  (and (>= reality u1) (<= reality u6))
)

(define-private (calculate-gap-score (background uint) (reality uint))
  (let
    (
      (base-gap (if (> background reality)
                    (- background reality)
                    (- reality background)))
      (multiplier (if (is-eq background BG-SPACE) u20 u10))
    )
    (* base-gap multiplier)
  )
)

(define-private (calculate-credibility (gap-score uint))
  (if (<= gap-score u20)
      u95
      (if (<= gap-score u50)
          u70
          (if (<= gap-score u80)
              u45
              u20)))
)

(define-private (assess-risk-level (gap-score uint))
  (if (<= gap-score u30)
      u1  ;; Low risk
      (if (<= gap-score u60)
          u2  ;; Medium risk
          u3)) ;; High risk
)

(define-private (is-believable-combination (background uint) (reality uint))
  (or
    (and (is-eq background BG-OFFICE) (is-eq reality REALITY-CLEAN-OFFICE))
    (and (is-eq background BG-BLUR) (>= reality u1))
    (and (is-eq background BG-BEACH) (is-eq reality REALITY-ACTUAL-BEACH)))
)

;; Read-only Functions
(define-read-only (get-user (user principal))
  (ok (map-get? users user))
)

(define-read-only (get-background-config (user principal) (config-id uint))
  (ok (map-get? background-configs { user: user, config-id: config-id }))
)

(define-read-only (get-reality-gap-report (report-id uint))
  (ok (map-get? reality-gap-reports report-id))
)

(define-read-only (get-credibility-history (user principal) (meeting-id uint))
  (ok (map-get? credibility-history { user: user, meeting-id: meeting-id }))
)

(define-read-only (get-background-stats (bg-type uint))
  (ok (map-get? background-statistics bg-type))
)

(define-read-only (get-total-users)
  (ok (var-get total-users))
)

(define-read-only (get-total-analyses)
  (ok (var-get total-analyses))
)

(define-read-only (get-average-gap-score)
  (ok (var-get average-gap-score))
)

(define-read-only (analyze-combination (background uint) (reality uint))
  (let
    (
      (gap (calculate-gap-score background reality))
      (cred (calculate-credibility gap))
      (risk (assess-risk-level gap))
    )
    (ok {
      gap-score: gap,
      credibility: cred,
      risk-level: risk,
      believable: (is-believable-combination background reality)
    })
  )
)

;; Public Functions
(define-public (register-user (background uint) (reality uint))
  (let
    (
      (user tx-sender)
      (gap (calculate-gap-score background reality))
      (credibility (calculate-credibility gap))
    )
    (asserts! (is-none (map-get? users user)) err-already-exists)
    (asserts! (is-valid-background background) err-invalid-input)
    (asserts! (is-valid-reality reality) err-invalid-input)
    (map-set users user
      {
        background-type: background,
        reality-state: reality,
        credibility-score: credibility,
        total-meetings: u0,
        busted-count: u0,
        last-analysis: stacks-block-height,
        is-verified: false
      }
    )
    (var-set total-users (+ (var-get total-users) u1))
    (ok credibility)
  )
)

(define-public (update-background (new-background uint))
  (let
    (
      (user tx-sender)
      (user-data (unwrap! (map-get? users user) err-not-found))
      (gap (calculate-gap-score new-background (get reality-state user-data)))
      (new-cred (calculate-credibility gap))
    )
    (asserts! (is-valid-background new-background) err-invalid-input)
    (map-set users user
      (merge user-data {
        background-type: new-background,
        credibility-score: new-cred,
        last-analysis: stacks-block-height
      })
    )
    (ok new-cred)
  )
)

(define-public (update-reality (new-reality uint))
  (let
    (
      (user tx-sender)
      (user-data (unwrap! (map-get? users user) err-not-found))
      (gap (calculate-gap-score (get background-type user-data) new-reality))
      (new-cred (calculate-credibility gap))
    )
    (asserts! (is-valid-reality new-reality) err-invalid-input)
    (map-set users user
      (merge user-data {
        reality-state: new-reality,
        credibility-score: new-cred,
        last-analysis: stacks-block-height
      })
    )
    (ok new-cred)
  )
)

(define-public (create-background-config (background uint) (reality uint))
  (let
    (
      (user tx-sender)
      (user-data (unwrap! (map-get? users user) err-not-found))
      (config-id (get total-meetings user-data))
      (gap (calculate-gap-score background reality))
      (credibility (calculate-credibility gap))
      (risk (assess-risk-level gap))
    )
    (asserts! (is-valid-background background) err-invalid-input)
    (asserts! (is-valid-reality reality) err-invalid-input)
    (map-set background-configs
      { user: user, config-id: config-id }
      {
        background-type: background,
        reality-state: reality,
        gap-score: gap,
        believability: credibility,
        risk-level: risk,
        created-at: stacks-block-height
      }
    )
    (ok config-id)
  )
)

(define-public (generate-reality-gap-report (notes (string-ascii 200)))
  (let
    (
      (user tx-sender)
      (user-data (unwrap! (map-get? users user) err-not-found))
      (report-id (var-get total-analyses))
      (gap (calculate-gap-score (get background-type user-data) (get reality-state user-data)))
    )
    (map-set reality-gap-reports report-id
      {
        user: user,
        background: (get background-type user-data),
        reality: (get reality-state user-data),
        gap-value: gap,
        credibility: (get credibility-score user-data),
        timestamp: stacks-block-height,
        notes: notes
      }
    )
    (var-set total-analyses (+ report-id u1))
    (var-set total-reality-gaps (+ (var-get total-reality-gaps) gap))
    (var-set average-gap-score (/ (var-get total-reality-gaps) (var-get total-analyses)))
    (ok report-id)
  )
)

(define-public (record-meeting-credibility (meeting-id uint) (initial uint) (final uint))
  (let
    (
      (user tx-sender)
      (user-data (unwrap! (map-get? users user) err-not-found))
      (adjustments (if (> initial final) (- initial final) (- final initial)))
      (passed (>= final CREDIBILITY-MEDIUM))
    )
    (map-set credibility-history
      { user: user, meeting-id: meeting-id }
      {
        initial-score: initial,
        final-score: final,
        adjustments: adjustments,
        passed: passed
      }
    )
    (map-set users user
      (merge user-data {
        total-meetings: (+ (get total-meetings user-data) u1),
        busted-count: (if passed (get busted-count user-data) (+ (get busted-count user-data) u1))
      })
    )
    (ok passed)
  )
)

(define-public (update-background-statistics (bg-type uint) (usage-delta uint) (cred uint) (failed bool))
  (let
    (
      (current-stats (default-to
        { usage-count: u0, average-credibility: u0, fail-rate: u0, recommended: true }
        (map-get? background-statistics bg-type)))
      (new-usage (+ (get usage-count current-stats) usage-delta))
      (new-avg (/ (+ (* (get average-credibility current-stats) (get usage-count current-stats)) cred) new-usage))
      (new-fails (if failed (+ (get fail-rate current-stats) u1) (get fail-rate current-stats)))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-valid-background bg-type) err-invalid-input)
    (map-set background-statistics bg-type
      {
        usage-count: new-usage,
        average-credibility: new-avg,
        fail-rate: new-fails,
        recommended: (>= new-avg CREDIBILITY-MEDIUM)
      }
    )
    (ok true)
  )
)

(define-public (verify-user (user principal))
  (let
    (
      (user-data (unwrap! (map-get? users user) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (>= (get credibility-score user-data) CREDIBILITY-HIGH) err-low-credibility)
    (map-set users user
      (merge user-data { is-verified: true })
    )
    (ok true)
  )
)


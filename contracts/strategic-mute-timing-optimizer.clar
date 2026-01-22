;; Strategic Mute Timing Optimizer
;; Ensures optimal mute/unmute timing during video calls
;; Tracks audio state and provides intelligent recommendations

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-unauthorized (err u104))

;; Audio states
(define-constant STATE-MUTED u1)
(define-constant STATE-UNMUTED u2)
(define-constant STATE-AUTO u3)

;; Meeting contexts
(define-constant CONTEXT-YAWNING u1)
(define-constant CONTEXT-EATING u2)
(define-constant CONTEXT-BACKGROUND-NOISE u3)
(define-constant CONTEXT-AGREEING u4)
(define-constant CONTEXT-CONTRIBUTING u5)
(define-constant CONTEXT-IDLE u6)

;; Data Variables
(define-data-var total-participants uint u0)
(define-data-var total-meetings uint u0)
(define-data-var global-mute-recommendations uint u0)

;; Data Maps
(define-map participants
  principal
  {
    audio-state: uint,
    meetings-attended: uint,
    total-mute-time: uint,
    total-unmute-time: uint,
    participation-score: uint,
    last-activity: uint,
    is-active: bool
  }
)

(define-map meeting-sessions
  uint
  {
    participant: principal,
    start-time: uint,
    end-time: uint,
    context: uint,
    mute-toggles: uint,
    recommendation-followed: bool
  }
)

(define-map mute-recommendations
  { participant: principal, timestamp: uint }
  {
    context: uint,
    should-mute: bool,
    reason: (string-ascii 100),
    confidence: uint
  }
)

(define-map audio-history
  { participant: principal, session-id: uint }
  {
    state-changes: uint,
    muted-duration: uint,
    unmuted-duration: uint,
    optimal-timing-score: uint
  }
)

;; Private Functions
(define-private (is-valid-state (state uint))
  (or (is-eq state STATE-MUTED)
      (is-eq state STATE-UNMUTED)
      (is-eq state STATE-AUTO))
)

(define-private (is-valid-context (context uint))
  (and (>= context u1) (<= context u6))
)

(define-private (calculate-participation-score (mute-time uint) (unmute-time uint) (toggles uint))
  (let
    (
      (total-time (+ mute-time unmute-time))
      (unmute-ratio (if (> total-time u0)
                       (/ (* unmute-time u100) total-time)
                       u0))
      (toggle-penalty (if (> toggles u20) u20 (/ toggles u2)))
    )
    (if (> unmute-ratio toggle-penalty)
        (- unmute-ratio toggle-penalty)
        u0)
  )
)

;; Read-only Functions
(define-read-only (get-participant (participant principal))
  (ok (map-get? participants participant))
)

(define-read-only (get-meeting-session (session-id uint))
  (ok (map-get? meeting-sessions session-id))
)

(define-read-only (get-mute-recommendation (participant principal) (timestamp uint))
  (ok (map-get? mute-recommendations { participant: participant, timestamp: timestamp }))
)

(define-read-only (get-audio-history (participant principal) (session-id uint))
  (ok (map-get? audio-history { participant: participant, session-id: session-id }))
)

(define-read-only (get-total-participants)
  (ok (var-get total-participants))
)

(define-read-only (get-total-meetings)
  (ok (var-get total-meetings))
)

(define-read-only (get-global-recommendations)
  (ok (var-get global-mute-recommendations))
)

(define-read-only (should-be-muted (context uint))
  (ok (or (is-eq context CONTEXT-YAWNING)
          (is-eq context CONTEXT-EATING)
          (is-eq context CONTEXT-BACKGROUND-NOISE)))
)

;; Public Functions
(define-public (register-participant)
  (let
    (
      (participant tx-sender)
    )
    (asserts! (is-none (map-get? participants participant)) err-already-exists)
    (map-set participants participant
      {
        audio-state: STATE-MUTED,
        meetings-attended: u0,
        total-mute-time: u0,
        total-unmute-time: u0,
        participation-score: u0,
        last-activity: stacks-block-height,
        is-active: true
      }
    )
    (var-set total-participants (+ (var-get total-participants) u1))
    (ok true)
  )
)

(define-public (update-audio-state (new-state uint))
  (let
    (
      (participant tx-sender)
      (current-data (unwrap! (map-get? participants participant) err-not-found))
    )
    (asserts! (is-valid-state new-state) err-invalid-input)
    (map-set participants participant
      (merge current-data {
        audio-state: new-state,
        last-activity: stacks-block-height
      })
    )
    (ok true)
  )
)

(define-public (start-meeting-session (context uint))
  (let
    (
      (participant tx-sender)
      (session-id (var-get total-meetings))
      (participant-data (unwrap! (map-get? participants participant) err-not-found))
    )
    (asserts! (is-valid-context context) err-invalid-input)
    (map-set meeting-sessions session-id
      {
        participant: participant,
        start-time: stacks-block-height,
        end-time: u0,
        context: context,
        mute-toggles: u0,
        recommendation-followed: false
      }
    )
    (map-set participants participant
      (merge participant-data {
        meetings-attended: (+ (get meetings-attended participant-data) u1)
      })
    )
    (var-set total-meetings (+ session-id u1))
    (ok session-id)
  )
)

(define-public (end-meeting-session (session-id uint))
  (let
    (
      (participant tx-sender)
      (session-data (unwrap! (map-get? meeting-sessions session-id) err-not-found))
    )
    (asserts! (is-eq (get participant session-data) participant) err-unauthorized)
    (asserts! (is-eq (get end-time session-data) u0) err-invalid-input)
    (map-set meeting-sessions session-id
      (merge session-data { end-time: stacks-block-height })
    )
    (ok true)
  )
)

(define-public (create-mute-recommendation (context uint) (reason (string-ascii 100)))
  (let
    (
      (participant tx-sender)
      (timestamp stacks-block-height)
      (should-mute (unwrap! (should-be-muted context) err-invalid-input))
      (confidence (if should-mute u95 u85))
    )
    (asserts! (is-valid-context context) err-invalid-input)
    (map-set mute-recommendations
      { participant: participant, timestamp: timestamp }
      {
        context: context,
        should-mute: should-mute,
        reason: reason,
        confidence: confidence
      }
    )
    (var-set global-mute-recommendations (+ (var-get global-mute-recommendations) u1))
    (ok should-mute)
  )
)

(define-public (record-audio-history (session-id uint) (state-changes uint) (muted-dur uint) (unmuted-dur uint))
  (let
    (
      (participant tx-sender)
      (participant-data (unwrap! (map-get? participants participant) err-not-found))
      (timing-score (calculate-participation-score muted-dur unmuted-dur state-changes))
    )
    (map-set audio-history
      { participant: participant, session-id: session-id }
      {
        state-changes: state-changes,
        muted-duration: muted-dur,
        unmuted-duration: unmuted-dur,
        optimal-timing-score: timing-score
      }
    )
    (map-set participants participant
      (merge participant-data {
        total-mute-time: (+ (get total-mute-time participant-data) muted-dur),
        total-unmute-time: (+ (get total-unmute-time participant-data) unmuted-dur),
        participation-score: timing-score
      })
    )
    (ok timing-score)
  )
)

(define-public (toggle-participant-status (participant principal) (active bool))
  (let
    (
      (participant-data (unwrap! (map-get? participants participant) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set participants participant
      (merge participant-data { is-active: active })
    )
    (ok true)
  )
)


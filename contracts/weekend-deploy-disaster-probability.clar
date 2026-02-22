;; title: weekend-deploy-disaster-probability
;; version: 1.0.0
;; summary: Predicts likelihood that Friday 5pm deployments require Saturday rollbacks
;; description: Tracks deployment patterns, incident rates, and calculates risk scores
;;              based on historical data to predict disaster probability

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-day (err u101))
(define-constant err-invalid-hour (err u102))
(define-constant err-deployment-not-found (err u103))
(define-constant err-invalid-outcome (err u104))
(define-constant err-invalid-severity (err u105))

;; Risk multipliers by day (0=Monday, 6=Sunday)
(define-constant monday-risk u10)
(define-constant tuesday-risk u8)
(define-constant wednesday-risk u12)
(define-constant thursday-risk u20)
(define-constant friday-risk u85)
(define-constant saturday-risk u95)
(define-constant sunday-risk u90)

;; Time risk multipliers
(define-constant morning-hours u5)    ;; 6-12
(define-constant afternoon-hours u15) ;; 12-17
(define-constant evening-hours u70)   ;; 17-22
(define-constant night-hours u90)     ;; 22-6

;; Data Variables
(define-data-var deployment-counter uint u0)
(define-data-var total-deployments uint u0)
(define-data-var total-incidents uint u0)
(define-data-var total-rollbacks uint u0)
(define-data-var high-risk-threshold uint u50)

;; Data Maps
(define-map deployments
  { deployment-id: uint }
  {
    deployer: principal,
    day-of-week: uint,
    hour: uint,
    block-height: uint,
    risk-score: uint,
    had-incident: bool,
    required-rollback: bool,
    severity: uint
  }
)

(define-map day-statistics
  { day: uint }
  {
    total-deploys: uint,
    total-incidents: uint,
    total-rollbacks: uint
  }
)

(define-map hour-statistics
  { hour: uint }
  {
    total-deploys: uint,
    total-incidents: uint,
    total-rollbacks: uint
  }
)

(define-map deployer-history
  { deployer: principal }
  {
    total-deployments: uint,
    successful-deployments: uint,
    failed-deployments: uint,
    reliability-score: uint
  }
)

;; Private Functions

(define-private (get-day-risk (day uint))
  (if (is-eq day u0) monday-risk
  (if (is-eq day u1) tuesday-risk
  (if (is-eq day u2) wednesday-risk
  (if (is-eq day u3) thursday-risk
  (if (is-eq day u4) friday-risk
  (if (is-eq day u5) saturday-risk
  (if (is-eq day u6) sunday-risk
  u50))))))))

(define-private (get-hour-risk (hour uint))
  (if (and (>= hour u6) (< hour u12)) morning-hours
  (if (and (>= hour u12) (< hour u17)) afternoon-hours
  (if (and (>= hour u17) (< hour u22)) evening-hours
  night-hours))))

(define-private (calculate-base-risk (day uint) (hour uint))
  (let (
    (day-risk (get-day-risk day))
    (hour-risk (get-hour-risk hour))
  )
  ;; Combine day and hour risk with weighted average
  (/ (+ (* day-risk u6) (* hour-risk u4)) u10)))

(define-private (calculate-historical-factor)
  (let (
    (total (var-get total-deployments))
    (incidents (var-get total-incidents))
  )
  (if (is-eq total u0)
    u50 ;; Default 50% if no history
    ;; Calculate incident rate as percentage
    (/ (* incidents u100) total))))

(define-private (update-day-stats (day uint) (had-incident bool) (had-rollback bool))
  (let (
    (current-stats (default-to 
      { total-deploys: u0, total-incidents: u0, total-rollbacks: u0 }
      (map-get? day-statistics { day: day })))
  )
  (map-set day-statistics
    { day: day }
    {
      total-deploys: (+ (get total-deploys current-stats) u1),
      total-incidents: (+ (get total-incidents current-stats) (if had-incident u1 u0)),
      total-rollbacks: (+ (get total-rollbacks current-stats) (if had-rollback u1 u0))
    })))

(define-private (update-hour-stats (hour uint) (had-incident bool) (had-rollback bool))
  (let (
    (current-stats (default-to 
      { total-deploys: u0, total-incidents: u0, total-rollbacks: u0 }
      (map-get? hour-statistics { hour: hour })))
  )
  (map-set hour-statistics
    { hour: hour }
    {
      total-deploys: (+ (get total-deploys current-stats) u1),
      total-incidents: (+ (get total-incidents current-stats) (if had-incident u1 u0)),
      total-rollbacks: (+ (get total-rollbacks current-stats) (if had-rollback u1 u0))
    })))

(define-private (update-deployer-stats (deployer principal) (had-incident bool))
  (let (
    (current-stats (default-to
      { total-deployments: u0, successful-deployments: u0, failed-deployments: u0, reliability-score: u100 }
      (map-get? deployer-history { deployer: deployer })))
    (new-total (+ (get total-deployments current-stats) u1))
    (new-successful (if had-incident (get successful-deployments current-stats) (+ (get successful-deployments current-stats) u1)))
    (new-failed (if had-incident (+ (get failed-deployments current-stats) u1) (get failed-deployments current-stats)))
  )
  (map-set deployer-history
    { deployer: deployer }
    {
      total-deployments: new-total,
      successful-deployments: new-successful,
      failed-deployments: new-failed,
      reliability-score: (if (> new-total u0) (/ (* new-successful u100) new-total) u100)
    })))

;; Public Functions

(define-public (record-deployment (day-of-week uint) (hour uint))
  (begin
    (asserts! (< day-of-week u7) err-invalid-day)
    (asserts! (< hour u24) err-invalid-hour)
    (let (
      (deployment-id (var-get deployment-counter))
      (base-risk (calculate-base-risk day-of-week hour))
      (historical-factor (calculate-historical-factor))
      (final-risk (/ (+ base-risk historical-factor) u2))
    )
    (map-set deployments
      { deployment-id: deployment-id }
      {
        deployer: tx-sender,
        day-of-week: day-of-week,
        hour: hour,
        block-height: stacks-block-height,
        risk-score: final-risk,
        had-incident: false,
        required-rollback: false,
        severity: u0
      })
    (var-set deployment-counter (+ deployment-id u1))
    (var-set total-deployments (+ (var-get total-deployments) u1))
    (update-day-stats day-of-week false false)
    (update-hour-stats hour false false)
    (update-deployer-stats tx-sender false)
    (ok deployment-id))))

(define-public (report-incident (deployment-id uint) (required-rollback bool) (severity uint))
  (let (
    (deployment (unwrap! (map-get? deployments { deployment-id: deployment-id }) err-deployment-not-found))
  )
  (asserts! (is-eq (get deployer deployment) tx-sender) err-owner-only)
  (asserts! (<= severity u10) err-invalid-severity)
  (map-set deployments
    { deployment-id: deployment-id }
    (merge deployment {
      had-incident: true,
      required-rollback: required-rollback,
      severity: severity
    }))
  (var-set total-incidents (+ (var-get total-incidents) u1))
  (if required-rollback
    (var-set total-rollbacks (+ (var-get total-rollbacks) u1))
    true)
  (update-day-stats (get day-of-week deployment) true required-rollback)
  (update-hour-stats (get hour deployment) true required-rollback)
  (update-deployer-stats tx-sender true)
  (ok true)))

(define-public (set-risk-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-threshold u100) err-invalid-outcome)
    (var-set high-risk-threshold new-threshold)
    (ok true)))

;; Read-Only Functions

(define-read-only (get-deployment-info (deployment-id uint))
  (map-get? deployments { deployment-id: deployment-id }))

(define-read-only (predict-risk (day-of-week uint) (hour uint))
  (begin
    (asserts! (< day-of-week u7) err-invalid-day)
    (asserts! (< hour u24) err-invalid-hour)
    (let (
      (base-risk (calculate-base-risk day-of-week hour))
      (historical-factor (calculate-historical-factor))
      (predicted-risk (/ (+ base-risk historical-factor) u2))
    )
    (ok {
      risk-score: predicted-risk,
      is-high-risk: (>= predicted-risk (var-get high-risk-threshold)),
      day-risk: (get-day-risk day-of-week),
      hour-risk: (get-hour-risk hour)
    }))))

(define-read-only (get-day-stats (day uint))
  (map-get? day-statistics { day: day }))

(define-read-only (get-hour-stats (hour uint))
  (map-get? hour-statistics { hour: hour }))

(define-read-only (get-deployer-stats (deployer principal))
  (map-get? deployer-history { deployer: deployer }))

(define-read-only (get-global-statistics)
  (ok {
    total-deployments: (var-get total-deployments),
    total-incidents: (var-get total-incidents),
    total-rollbacks: (var-get total-rollbacks),
    incident-rate: (if (> (var-get total-deployments) u0)
      (/ (* (var-get total-incidents) u100) (var-get total-deployments))
      u0),
    rollback-rate: (if (> (var-get total-deployments) u0)
      (/ (* (var-get total-rollbacks) u100) (var-get total-deployments))
      u0)
  }))

(define-read-only (is-friday-evening (day uint) (hour uint))
  (and (is-eq day u4) (>= hour u17)))

(define-read-only (get-contract-owner)
  contract-owner)


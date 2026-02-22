;; title: technical-debt-interest-rate-compound-calculator
;; version: 1.0.0
;; summary: Demonstrates how 'quick hack for demo' becomes 3-month refactor project
;; description: Tracks technical debt accumulation over time and calculates the compound
;;              interest effect of deferred improvements

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-debt-not-found (err u201))
(define-constant err-invalid-amount (err u202))
(define-constant err-invalid-rate (err u203))
(define-constant err-invalid-complexity (err u204))
(define-constant err-unauthorized (err u205))
(define-constant err-already-resolved (err u206))

;; Complexity multipliers (1-10 scale)
(define-constant trivial-complexity u1)
(define-constant low-complexity u2)
(define-constant medium-complexity u4)
(define-constant high-complexity u7)
(define-constant critical-complexity u10)

;; Default interest rates (per block, as percentage)
(define-constant default-interest-rate u2)  ;; 2% per period
(define-constant quick-hack-rate u5)        ;; 5% for quick hacks
(define-constant demo-code-rate u8)         ;; 8% for demo code
(define-constant workaround-rate u3)        ;; 3% for workarounds

;; Data Variables
(define-data-var debt-counter uint u0)
(define-data-var total-debt-items uint u0)
(define-data-var total-debt-cost uint u0)
(define-data-var total-resolved-debt uint u0)
(define-data-var total-accumulated-interest uint u0)
(define-data-var compound-period uint u100) ;; Blocks per compounding period

;; Data Maps
(define-map technical-debt
  { debt-id: uint }
  {
    creator: principal,
    description: (string-ascii 256),
    initial-cost: uint,
    current-cost: uint,
    interest-rate: uint,
    complexity: uint,
    created-at: uint,
    last-updated: uint,
    is-resolved: bool,
    resolution-cost: uint,
    debt-type: (string-ascii 50)
  }
)

(define-map project-debt-summary
  { project: (string-ascii 100) }
  {
    total-items: uint,
    total-cost: uint,
    resolved-items: uint,
    average-age: uint
  }
)

(define-map developer-debt-history
  { developer: principal }
  {
    created-debt-items: uint,
    resolved-debt-items: uint,
    total-debt-created: uint,
    total-debt-resolved: uint,
    debt-creation-rate: uint
  }
)

(define-map debt-categories
  { category: (string-ascii 50) }
  {
    item-count: uint,
    total-cost: uint,
    average-interest-rate: uint
  }
)

;; Private Functions

(define-private (get-complexity-multiplier (complexity uint))
  (if (is-eq complexity u1) trivial-complexity
  (if (is-eq complexity u2) low-complexity
  (if (is-eq complexity u3) medium-complexity
  (if (is-eq complexity u4) high-complexity
  (if (is-eq complexity u5) critical-complexity
  medium-complexity))))))

(define-private (calculate-periods-elapsed (created-at uint) (current-block uint))
  (let (
    (blocks-elapsed (- current-block created-at))
    (period (var-get compound-period))
  )
  (/ blocks-elapsed period)))

;; Simplified compound interest - approximation for small rates
(define-private (calculate-compound-cost (principal uint) (rate uint) (periods uint))
  (if (is-eq periods u0)
    principal
    ;; Simple compound: amount * (1 + rate/100)^periods
    ;; Approximation: amount * (100 + rate*periods)/100 for simplicity
    (/ (* principal (+ u100 (* rate periods))) u100)))

(define-private (calculate-current-debt-cost (initial-cost uint) (rate uint) (complexity uint) (created-at uint))
  (let (
    (periods (calculate-periods-elapsed created-at stacks-block-height))
    (complexity-mult (get-complexity-multiplier complexity))
    (adjusted-rate (* rate complexity-mult))
  )
  (calculate-compound-cost initial-cost adjusted-rate periods)))

(define-private (update-category-stats (category (string-ascii 50)) (cost uint) (rate uint))
  (let (
    (current-stats (default-to
      { item-count: u0, total-cost: u0, average-interest-rate: u0 }
      (map-get? debt-categories { category: category })))
    (new-count (+ (get item-count current-stats) u1))
    (new-total (+ (get total-cost current-stats) cost))
  )
  (map-set debt-categories
    { category: category }
    {
      item-count: new-count,
      total-cost: new-total,
      average-interest-rate: (/ (+ (* (get average-interest-rate current-stats) (get item-count current-stats)) rate) new-count)
    })))

(define-private (update-developer-stats (developer principal) (cost uint) (is-creation bool))
  (let (
    (current-stats (default-to
      { created-debt-items: u0, resolved-debt-items: u0, total-debt-created: u0, total-debt-resolved: u0, debt-creation-rate: u0 }
      (map-get? developer-debt-history { developer: developer })))
  )
  (if is-creation
    (map-set developer-debt-history
      { developer: developer }
      {
        created-debt-items: (+ (get created-debt-items current-stats) u1),
        resolved-debt-items: (get resolved-debt-items current-stats),
        total-debt-created: (+ (get total-debt-created current-stats) cost),
        total-debt-resolved: (get total-debt-resolved current-stats),
        debt-creation-rate: (/ (+ (get total-debt-created current-stats) cost) (+ (get created-debt-items current-stats) u1))
      })
    (map-set developer-debt-history
      { developer: developer }
      {
        created-debt-items: (get created-debt-items current-stats),
        resolved-debt-items: (+ (get resolved-debt-items current-stats) u1),
        total-debt-created: (get total-debt-created current-stats),
        total-debt-resolved: (+ (get total-debt-resolved current-stats) cost),
        debt-creation-rate: (get debt-creation-rate current-stats)
      }))))

(define-private (update-project-stats (project (string-ascii 100)) (cost uint) (is-resolution bool))
  (let (
    (current-stats (default-to
      { total-items: u0, total-cost: u0, resolved-items: u0, average-age: u0 }
      (map-get? project-debt-summary { project: project })))
  )
  (if is-resolution
    (map-set project-debt-summary
      { project: project }
      {
        total-items: (get total-items current-stats),
        total-cost: (get total-cost current-stats),
        resolved-items: (+ (get resolved-items current-stats) u1),
        average-age: (get average-age current-stats)
      })
    (map-set project-debt-summary
      { project: project }
      {
        total-items: (+ (get total-items current-stats) u1),
        total-cost: (+ (get total-cost current-stats) cost),
        resolved-items: (get resolved-items current-stats),
        average-age: (get average-age current-stats)
      }))))

;; Public Functions

(define-public (create-debt-item (description (string-ascii 256)) (initial-cost uint) (complexity uint) (debt-type (string-ascii 50)))
  (begin
    (asserts! (> initial-cost u0) err-invalid-amount)
    (asserts! (<= complexity u5) err-invalid-complexity)
    (let (
      (debt-id (var-get debt-counter))
      (interest-rate (if (is-eq debt-type "quick-hack") quick-hack-rate
                      (if (is-eq debt-type "demo-code") demo-code-rate
                      (if (is-eq debt-type "workaround") workaround-rate
                      default-interest-rate))))
    )
    (map-set technical-debt
      { debt-id: debt-id }
      {
        creator: tx-sender,
        description: description,
        initial-cost: initial-cost,
        current-cost: initial-cost,
        interest-rate: interest-rate,
        complexity: complexity,
        created-at: stacks-block-height,
        last-updated: stacks-block-height,
        is-resolved: false,
        resolution-cost: u0,
        debt-type: debt-type
      })
    (var-set debt-counter (+ debt-id u1))
    (var-set total-debt-items (+ (var-get total-debt-items) u1))
    (var-set total-debt-cost (+ (var-get total-debt-cost) initial-cost))
    (update-category-stats debt-type initial-cost interest-rate)
    (update-developer-stats tx-sender initial-cost true)
    (ok debt-id))))

(define-public (update-debt-cost (debt-id uint))
  (let (
    (debt (unwrap! (map-get? technical-debt { debt-id: debt-id }) err-debt-not-found))
  )
  (asserts! (not (get is-resolved debt)) err-already-resolved)
  (let (
    (new-cost (calculate-current-debt-cost
      (get initial-cost debt)
      (get interest-rate debt)
      (get complexity debt)
      (get created-at debt)))
    (interest-accrued (- new-cost (get current-cost debt)))
  )
  (map-set technical-debt
    { debt-id: debt-id }
    (merge debt {
      current-cost: new-cost,
      last-updated: stacks-block-height
    }))
  (var-set total-debt-cost (+ (- (var-get total-debt-cost) (get current-cost debt)) new-cost))
  (var-set total-accumulated-interest (+ (var-get total-accumulated-interest) interest-accrued))
  (ok new-cost))))

(define-public (resolve-debt-item (debt-id uint) (resolution-cost uint))
  (let (
    (debt (unwrap! (map-get? technical-debt { debt-id: debt-id }) err-debt-not-found))
  )
  (asserts! (is-eq (get creator debt) tx-sender) err-unauthorized)
  (asserts! (not (get is-resolved debt)) err-already-resolved)
  (asserts! (> resolution-cost u0) err-invalid-amount)
  ;; Update to current cost first
  (unwrap! (update-debt-cost debt-id) err-debt-not-found)
  (let (
    (updated-debt (unwrap! (map-get? technical-debt { debt-id: debt-id }) err-debt-not-found))
  )
  (map-set technical-debt
    { debt-id: debt-id }
    (merge updated-debt {
      is-resolved: true,
      resolution-cost: resolution-cost,
      last-updated: stacks-block-height
    }))
  (var-set total-resolved-debt (+ (var-get total-resolved-debt) u1))
  (var-set total-debt-cost (- (var-get total-debt-cost) (get current-cost updated-debt)))
  (update-developer-stats tx-sender resolution-cost false)
  (ok true))))

(define-public (set-compound-period (new-period uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-period u0) err-invalid-amount)
    (var-set compound-period new-period)
    (ok true)))

;; Read-Only Functions

(define-read-only (get-debt-info (debt-id uint))
  (map-get? technical-debt { debt-id: debt-id }))

(define-read-only (calculate-projected-cost (debt-id uint) (periods-ahead uint))
  (let (
    (debt (unwrap! (map-get? technical-debt { debt-id: debt-id }) err-debt-not-found))
  )
  (asserts! (not (get is-resolved debt)) err-already-resolved)
  (let (
    (current-periods (calculate-periods-elapsed (get created-at debt) stacks-block-height))
    (total-periods (+ current-periods periods-ahead))
    (complexity-mult (get-complexity-multiplier (get complexity debt)))
    (adjusted-rate (* (get interest-rate debt) complexity-mult))
    (projected-cost (calculate-compound-cost (get initial-cost debt) adjusted-rate total-periods))
  )
  (ok {
    current-cost: (get current-cost debt),
    projected-cost: projected-cost,
    additional-cost: (- projected-cost (get current-cost debt)),
    periods-ahead: periods-ahead
  }))))

(define-read-only (get-category-stats (category (string-ascii 50)))
  (map-get? debt-categories { category: category }))

(define-read-only (get-developer-stats (developer principal))
  (map-get? developer-debt-history { developer: developer }))

(define-read-only (get-project-summary (project (string-ascii 100)))
  (map-get? project-debt-summary { project: project }))

(define-read-only (get-global-debt-statistics)
  (ok {
    total-debt-items: (var-get total-debt-items),
    total-debt-cost: (var-get total-debt-cost),
    total-resolved-debt: (var-get total-resolved-debt),
    total-accumulated-interest: (var-get total-accumulated-interest),
    average-debt-per-item: (if (> (var-get total-debt-items) u0)
      (/ (var-get total-debt-cost) (var-get total-debt-items))
      u0),
    resolution-rate: (if (> (var-get total-debt-items) u0)
      (/ (* (var-get total-resolved-debt) u100) (var-get total-debt-items))
      u0)
  }))

(define-read-only (estimate-refactor-time (initial-cost uint) (periods-deferred uint) (complexity uint))
  (begin
    (asserts! (<= complexity u5) err-invalid-complexity)
    (let (
      (complexity-mult (get-complexity-multiplier complexity))
      (adjusted-rate (* default-interest-rate complexity-mult))
      (final-cost (calculate-compound-cost initial-cost adjusted-rate periods-deferred))
      (cost-multiplier (if (> initial-cost u0) (/ final-cost initial-cost) u1))
    )
    (ok {
      initial-estimate: initial-cost,
      final-cost: final-cost,
      cost-increase: (- final-cost initial-cost),
      multiplier: cost-multiplier,
      warning: (if (> cost-multiplier u5) "Critical: Refactor cost exceeds 5x initial estimate" "Manageable debt level")
    }))))

(define-read-only (get-contract-owner)
  contract-owner)


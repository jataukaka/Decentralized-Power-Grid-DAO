;; contracts/battery-storage.clar
;; Battery/Energy Storage Management System
;; Clarity v3
;;
;; Independent battery management module enabling registration, charge/discharge,
;; health tracking, maintenance scheduling, and rewards accrual for grid stabilization.
;; No cross-contract calls; integrates with token economy via on-ledger reward accounting and events.

;; Error constants (aligned with existing conventions)
(define-constant ERR-UNAUTHORIZED (err u1000))
(define-constant ERR-INVALID-CAPACITY (err u1001))
(define-constant ERR-INVALID-EFFICIENCY (err u1002)) ;; out of 10_000 bps
(define-constant ERR-NOT-FOUND (err u1003))
(define-constant ERR-OVER-CAPACITY (err u1004))
(define-constant ERR-INSUFFICIENT-ENERGY (err u1005))
(define-constant ERR-INVALID-HEALTH (err u1006)) ;; out of 10_000 bps
(define-constant ERR-MAINTENANCE-DUE (err u1007))
(define-constant ERR-INVALID-INTERVAL (err u1008))
(define-constant ERR-ZERO-AMOUNT (err u1009))

;; Contract admin (deployer by default)
(define-data-var admin principal tx-sender)
(define-data-var next-battery-id uint u1)

;; Core battery state
(define-map batteries
    { id: uint }
    {
        owner: principal,
        capacity: uint,
        efficiency-bps: uint, ;; 0..10000 (basis points)
        health-bps: uint, ;; 0..10000 (basis points)
        service-interval: uint, ;; blocks
        last-service-height: uint,
        stored-energy: uint,
        cycles: uint,
    }
)

;; Per-battery accrued rewards
(define-map battery-rewards
    { id: uint }
    {
        accrued: uint,
        last-updated: uint,
    }
)

;; Per-owner pending rewards (ledger for external token distribution)
(define-map owner-pending-rewards
    { owner: principal }
    { amount: uint }
)

;; === READ-ONLY FUNCTIONS ===

;; Get battery details
(define-read-only (get-battery (id uint))
    (match (map-get? batteries { id: id })
        battery (ok battery)
        ERR-NOT-FOUND
    )
)

;; Check if maintenance is due for a battery
(define-read-only (is-maintenance-due (id uint))
    (match (map-get? batteries { id: id })
        battery (let (
                (last (get last-service-height battery))
                (interval (get service-interval battery))
                (now stacks-block-height)
            )
            (ok (>= (- now last) interval))
        )
        ERR-NOT-FOUND
    )
)

;; Get battery rewards
(define-read-only (get-battery-rewards (id uint))
    (default-to {
        accrued: u0,
        last-updated: u0,
    }
        (map-get? battery-rewards { id: id })
    )
)

;; Get owner pending rewards
(define-read-only (get-owner-pending (who principal))
    (default-to { amount: u0 } (map-get? owner-pending-rewards { owner: who }))
)

;; Get current admin
(define-read-only (get-admin)
    (var-get admin)
)

;; Get next battery ID
(define-read-only (get-next-battery-id)
    (var-get next-battery-id)
)

;; === ADMIN CONTROLS ===

;; Set new admin (admin only)
(define-public (set-admin (new principal))
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) ERR-UNAUTHORIZED)
        (var-set admin new)
        (ok true)
    )
)

;; === BATTERY OPERATIONS ===

;; Register a new battery
(define-public (register-battery
        (capacity uint)
        (efficiency-bps uint)
        (service-interval uint)
        (health-bps uint)
    )
    (begin
        (asserts! (> capacity u0) ERR-INVALID-CAPACITY)
        (asserts! (<= efficiency-bps u10000) ERR-INVALID-EFFICIENCY)
        (asserts! (> service-interval u0) ERR-INVALID-INTERVAL)
        (asserts! (<= health-bps u10000) ERR-INVALID-HEALTH)
        (let ((id (var-get next-battery-id)))
            (map-set batteries { id: id } {
                owner: tx-sender,
                capacity: capacity,
                efficiency-bps: efficiency-bps,
                health-bps: health-bps,
                service-interval: service-interval,
                last-service-height: stacks-block-height,
                stored-energy: u0,
                cycles: u0,
            })
            (map-set battery-rewards { id: id } {
                accrued: u0,
                last-updated: stacks-block-height,
            })
            (var-set next-battery-id (+ id u1))
            (print {
                event: "battery-registered",
                id: id,
                owner: tx-sender,
                capacity: capacity,
            })
            (ok id)
        )
    )
)

;; Internal: Apply efficiency losses to energy amounts
(define-private (apply-efficiency
        (amount uint)
        (efficiency-bps uint)
    )
    (/ (* amount efficiency-bps) u10000)
)

;; Charge battery (owner only)
(define-public (charge
        (id uint)
        (amount uint)
    )
    (begin
        (asserts! (> amount u0) ERR-ZERO-AMOUNT)
        (match (map-get? batteries { id: id })
            battery (begin
                (asserts! (is-eq (get owner battery) tx-sender) ERR-UNAUTHORIZED)
                (let (
                        (eff (get efficiency-bps battery))
                        (cap (get capacity battery))
                        (stored (get stored-energy battery))
                        (added (apply-efficiency amount eff))
                    )
                    (asserts! (<= (+ stored added) cap) ERR-OVER-CAPACITY)
                    (map-set batteries { id: id }
                        (merge battery { stored-energy: (+ stored added) })
                    )
                    (print {
                        event: "battery-charged",
                        id: id,
                        input: amount,
                        stored: added,
                        efficiency: eff,
                    })
                    (ok added)
                )
            )
            ERR-NOT-FOUND
        )
    )
)

;; Discharge battery (owner only)
(define-public (discharge
        (id uint)
        (amount uint)
    )
    (begin
        (asserts! (> amount u0) ERR-ZERO-AMOUNT)
        (match (map-get? batteries { id: id })
            battery (begin
                (asserts! (is-eq (get owner battery) tx-sender) ERR-UNAUTHORIZED)
                (let (
                        (eff (get efficiency-bps battery))
                        (stored (get stored-energy battery))
                        (needed (apply-efficiency amount eff))
                        (cycles (get cycles battery))
                    )
                    (asserts! (>= stored needed) ERR-INSUFFICIENT-ENERGY)
                    (map-set batteries { id: id }
                        (merge battery {
                            stored-energy: (- stored needed),
                            cycles: (+ cycles u1),
                        })
                    )
                    (print {
                        event: "battery-discharged",
                        id: id,
                        output: amount,
                        consumed: needed,
                        efficiency: eff,
                        cycles: (+ cycles u1),
                    })
                    (ok needed)
                )
            )
            ERR-NOT-FOUND
        )
    )
)

;; Mark maintenance performed and optionally update health/interval (owner or admin)
(define-public (mark-maintained
        (id uint)
        (new-health-bps (optional uint))
        (new-interval (optional uint))
    )
    (match (map-get? batteries { id: id })
        battery (begin
            (asserts!
                (or (is-eq tx-sender (var-get admin)) (is-eq tx-sender (get owner battery)))
                ERR-UNAUTHORIZED
            )
            (let (
                    (health (default-to (get health-bps battery) new-health-bps))
                    (interval (default-to (get service-interval battery) new-interval))
                )
                (asserts! (<= health u10000) ERR-INVALID-HEALTH)
                (asserts! (> interval u0) ERR-INVALID-INTERVAL)
                (map-set batteries { id: id }
                    (merge battery {
                        health-bps: health,
                        service-interval: interval,
                        last-service-height: stacks-block-height,
                    })
                )
                (print {
                    event: "battery-maintained",
                    id: id,
                    health: health,
                    interval: interval,
                })
                (ok true)
            )
        )
        ERR-NOT-FOUND
    )
)

;; Record grid stabilization service (any caller - grid operator function)
(define-public (record-stabilization
        (id uint)
        (energy uint)
        (direction bool)
    )
    (begin
        (asserts! (> energy u0) ERR-ZERO-AMOUNT)
        (match (map-get? batteries { id: id })
            battery (let (
                    (health (get health-bps battery))
                    (eff (get efficiency-bps battery))
                    ;; Reward calculation: base rate * energy * efficiency * health
                    (base-rate u10) ;; 10 reward units per unit energy (configurable)
                    (raw-reward (/ (* (* energy eff) health) u10000))
                    (reward (* raw-reward base-rate))
                    (owner (get owner battery))
                    (prev-battery (default-to {
                        accrued: u0,
                        last-updated: u0,
                    }
                        (map-get? battery-rewards { id: id })
                    ))
                    (prev-owner (default-to { amount: u0 }
                        (map-get? owner-pending-rewards { owner: owner })
                    ))
                )
                (map-set battery-rewards { id: id } {
                    accrued: (+ (get accrued prev-battery) reward),
                    last-updated: stacks-block-height,
                })
                (map-set owner-pending-rewards { owner: owner } { amount: (+ (get amount prev-owner) reward) })
                (print {
                    event: "stabilization-service",
                    id: id,
                    energy: energy,
                    direction: direction,
                    reward: reward,
                    owner: owner,
                    total-pending: (+ (get amount prev-owner) reward),
                })
                (ok reward)
            )
            ERR-NOT-FOUND
        )
    )
)

;; Admin-only function to mark pending rewards as claimed (integration hook)
(define-public (mark-rewards-claimed
        (owner principal)
        (amount uint)
    )
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) ERR-UNAUTHORIZED)
        (let ((prev (default-to { amount: u0 }
                (map-get? owner-pending-rewards { owner: owner })
            )))
            (asserts! (>= (get amount prev) amount) ERR-INSUFFICIENT-ENERGY)
            (map-set owner-pending-rewards { owner: owner } { amount: (- (get amount prev) amount) })
            (print {
                event: "rewards-claimed",
                owner: owner,
                amount: amount,
                remaining: (- (get amount prev) amount),
            })
            (ok true)
        )
    )
)

;; contracts/demand-response.clar
;; Demand Response and Load Balancing System
;; Clarity v3
;;
;; Independent module for time-based pricing, demand response events, and load balancing incentives.
;; No cross-contract calls; standalone reward accounting with internal balances.

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u2000))
(define-constant ERR-NOT-FOUND (err u2001))
(define-constant ERR-INVALID-AMOUNT (err u2002))
(define-constant ERR-ALREADY-EXISTS (err u2003))
(define-constant ERR-EVENT-CLOSED (err u2004))
(define-constant ERR-EVENT-OPEN (err u2005))
(define-constant ERR-NOT-PARTICIPANT (err u2006))
(define-constant ERR-NOT-FINISHED (err u2007))
(define-constant ERR-ALREADY-CLAIMED (err u2008))
(define-constant ERR-OUT-OF-WINDOW (err u2009))
(define-constant ERR-INVALID-WINDOW (err u2010))

;; Data vars
(define-data-var admin principal tx-sender)
(define-data-var next-event-id uint u1)
(define-data-var next-window-id uint u1)
(define-data-var peak-price uint u150)
(define-data-var off-peak-price uint u100)

;; Peak time windows
(define-map peak-windows
    { id: uint }
    {
        start-height: uint,
        end-height: uint,
    }
)

;; Demand response events
(define-map events
    { id: uint }
    {
        creator: principal,
        start-height: uint,
        end-height: uint,
        target-reduction: uint,
        incentive-rate: uint,
        penalty-rate: uint,
        finalized: bool,
    }
)

;; User commitments for events
(define-map commitments
    {
        event-id: uint,
        user: principal,
    }
    {
        amount: uint,
        ts: uint,
    }
)

;; Actual load shifts reported
(define-map actuals
    {
        event-id: uint,
        user: principal,
    }
    { shifted: uint }
)

;; Calculated rewards
(define-map rewards
    {
        event-id: uint,
        user: principal,
    }
    {
        amount: uint,
        claimed: bool,
    }
)

;; User balances (internal ledger)
(define-map balances
    { user: principal }
    uint
)

;; === ADMIN FUNCTIONS ===

;; Set peak and off-peak prices (admin only)
(define-public (set-prices
        (peak uint)
        (offpeak uint)
    )
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) ERR-UNAUTHORIZED)
        (asserts! (> peak u0) ERR-INVALID-AMOUNT)
        (asserts! (> offpeak u0) ERR-INVALID-AMOUNT)
        (var-set peak-price peak)
        (var-set off-peak-price offpeak)
        (print {
            event: "prices-updated",
            peak: peak,
            offpeak: offpeak,
        })
        (ok true)
    )
)

;; Add a peak time window (admin only)
(define-public (add-peak-window
        (start-height uint)
        (end-height uint)
    )
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) ERR-UNAUTHORIZED)
        (asserts! (<= start-height end-height) ERR-INVALID-WINDOW)
        (let ((id (var-get next-window-id)))
            (map-set peak-windows { id: id } {
                start-height: start-height,
                end-height: end-height,
            })
            (var-set next-window-id (+ id u1))
            (print {
                event: "peak-window-added",
                id: id,
                start: start-height,
                end: end-height,
            })
            (ok id)
        )
    )
)

;; Remove a peak window (admin only)
(define-public (remove-peak-window (id uint))
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) ERR-UNAUTHORIZED)
        (asserts! (is-some (map-get? peak-windows { id: id })) ERR-NOT-FOUND)
        (map-delete peak-windows { id: id })
        (print {
            event: "peak-window-removed",
            id: id,
        })
        (ok true)
    )
)

;; Create a demand response event (admin only)
(define-public (create-event
        (start-height uint)
        (end-height uint)
        (target-reduction uint)
        (incentive-rate uint)
        (penalty-rate uint)
    )
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) ERR-UNAUTHORIZED)
        (asserts! (<= start-height end-height) ERR-INVALID-WINDOW)
        (asserts! (> target-reduction u0) ERR-INVALID-AMOUNT)
        (asserts! (> incentive-rate u0) ERR-INVALID-AMOUNT)
        (let ((id (var-get next-event-id)))
            (map-set events { id: id } {
                creator: tx-sender,
                start-height: start-height,
                end-height: end-height,
                target-reduction: target-reduction,
                incentive-rate: incentive-rate,
                penalty-rate: penalty-rate,
                finalized: false,
            })
            (var-set next-event-id (+ id u1))
            (print {
                event: "demand-event-created",
                id: id,
                start: start-height,
                end: end-height,
                target: target-reduction,
                incentive: incentive-rate,
                penalty: penalty-rate,
            })
            (ok id)
        )
    )
)

;; Finalize event and compute rewards (admin only)
(define-public (finalize-event (event-id uint))
    (match (map-get? events { id: event-id })
        event-data (begin
            (asserts! (is-eq tx-sender (var-get admin)) ERR-UNAUTHORIZED)
            (asserts! (> stacks-block-height (get end-height event-data))
                ERR-NOT-FINISHED
            )
            (asserts! (not (get finalized event-data)) ERR-EVENT-CLOSED)
            (map-set events { id: event-id }
                (merge event-data { finalized: true })
            )
            (print {
                event: "demand-event-finalized",
                id: event-id,
            })
            (ok true)
        )
        ERR-NOT-FOUND
    )
)

;; === PARTICIPANT FUNCTIONS ===

;; Commit to shift load during an event
(define-public (commit-load-shift
        (event-id uint)
        (amount uint)
    )
    (match (map-get? events { id: event-id })
        event-data (begin
            (asserts! (> amount u0) ERR-INVALID-AMOUNT)
            (asserts! (>= stacks-block-height (get start-height event-data))
                ERR-OUT-OF-WINDOW
            )
            (asserts! (<= stacks-block-height (get end-height event-data))
                ERR-OUT-OF-WINDOW
            )
            (asserts!
                (is-none (map-get? commitments {
                    event-id: event-id,
                    user: tx-sender,
                }))
                ERR-ALREADY-EXISTS
            )
            (map-set commitments {
                event-id: event-id,
                user: tx-sender,
            } {
                amount: amount,
                ts: stacks-block-height,
            })
            (print {
                event: "load-shift-committed",
                event-id: event-id,
                user: tx-sender,
                amount: amount,
            })
            (ok true)
        )
        ERR-NOT-FOUND
    )
)

;; Report actual load shifted (after event ends)
(define-public (report-actual-shift
        (event-id uint)
        (shifted uint)
    )
    (match (map-get? events { id: event-id })
        event-data (begin
            (asserts! (> stacks-block-height (get end-height event-data))
                ERR-NOT-FINISHED
            )
            (asserts!
                (is-some (map-get? commitments {
                    event-id: event-id,
                    user: tx-sender,
                }))
                ERR-NOT-PARTICIPANT
            )
            (asserts!
                (is-none (map-get? actuals {
                    event-id: event-id,
                    user: tx-sender,
                }))
                ERR-ALREADY-EXISTS
            )
            (map-set actuals {
                event-id: event-id,
                user: tx-sender,
            } { shifted: shifted }
            )
            ;; Auto-compute reward if event is finalized
            (match (map-get? events { id: event-id })
                evt (if (get finalized evt)
                    (begin
                        (try! (compute-reward event-id tx-sender))
                        (ok true)
                    )
                    (ok true)
                )
                (ok true)
            )
        )
        ERR-NOT-FOUND
    )
)

;; Claim reward for an event
(define-public (claim-reward (event-id uint))
    (match (map-get? rewards {
        event-id: event-id,
        user: tx-sender,
    })
        reward-data (begin
            (asserts! (not (get claimed reward-data)) ERR-ALREADY-CLAIMED)
            (let (
                    (reward-amount (get amount reward-data))
                    (current-balance (default-to u0 (map-get? balances { user: tx-sender })))
                )
                (map-set rewards {
                    event-id: event-id,
                    user: tx-sender,
                }
                    (merge reward-data { claimed: true })
                )
                (map-set balances { user: tx-sender }
                    (+ current-balance reward-amount)
                )
                (print {
                    event: "reward-claimed",
                    event-id: event-id,
                    user: tx-sender,
                    amount: reward-amount,
                })
                (ok reward-amount)
            )
        )
        ERR-NOT-FOUND
    )
)

;; === PRIVATE HELPER ===

;; Compute reward for a user based on commitment and actual shift
(define-private (compute-reward
        (event-id uint)
        (user principal)
    )
    (match (map-get? events { id: event-id })
        event-data (match (map-get? commitments {
            event-id: event-id,
            user: user,
        })
            commitment-data (match (map-get? actuals {
                event-id: event-id,
                user: user,
            })
                actual-data (let (
                        (committed (get amount commitment-data))
                        (shifted (get shifted actual-data))
                        (incentive-rate (get incentive-rate event-data))
                        (penalty-rate (get penalty-rate event-data))
                        ;; Reward = min(shifted, committed) * incentive-rate
                        (effective-shift (if (<= shifted committed)
                            shifted
                            committed
                        ))
                        (base-reward (* effective-shift incentive-rate))
                        ;; Penalty if shortfall exists
                        (shortfall (if (> committed shifted)
                            (- committed shifted)
                            u0
                        ))
                        (penalty (* shortfall penalty-rate))
                        ;; Net reward (floor at zero)
                        (net-reward (if (>= base-reward penalty)
                            (- base-reward penalty)
                            u0
                        ))
                    )
                    (map-set rewards {
                        event-id: event-id,
                        user: user,
                    } {
                        amount: net-reward,
                        claimed: false,
                    })
                    (print {
                        event: "reward-computed",
                        event-id: event-id,
                        user: user,
                        committed: committed,
                        shifted: shifted,
                        reward: base-reward,
                        penalty: penalty,
                        net: net-reward,
                    })
                    (ok net-reward)
                )
                ERR-NOT-FOUND
            )
            ERR-NOT-FOUND
        )
        ERR-NOT-FOUND
    )
)

;; === READ-ONLY FUNCTIONS ===

;; Check if current block height is within any peak window
(define-read-only (is-peak-now)
    (let (
            (current-height stacks-block-height)
            (window-1 (map-get? peak-windows { id: u1 }))
            (window-2 (map-get? peak-windows { id: u2 }))
            (window-3 (map-get? peak-windows { id: u3 }))
            (window-4 (map-get? peak-windows { id: u4 }))
            (window-5 (map-get? peak-windows { id: u5 }))
        )
        (or
            (match window-1
                w (and (>= current-height (get start-height w)) (<= current-height (get end-height w)))
                false
            )
            (match window-2
                w (and (>= current-height (get start-height w)) (<= current-height (get end-height w)))
                false
            )
            (match window-3
                w (and (>= current-height (get start-height w)) (<= current-height (get end-height w)))
                false
            )
            (match window-4
                w (and (>= current-height (get start-height w)) (<= current-height (get end-height w)))
                false
            )
            (match window-5
                w (and (>= current-height (get start-height w)) (<= current-height (get end-height w)))
                false
            )
        )
    )
)

;; Get current energy price based on peak/off-peak
(define-read-only (current-price)
    (if (is-peak-now)
        (var-get peak-price)
        (var-get off-peak-price)
    )
)

;; Get event details
(define-read-only (get-event (event-id uint))
    (map-get? events { id: event-id })
)

;; Get user commitment for an event
(define-read-only (get-commitment
        (event-id uint)
        (user principal)
    )
    (map-get? commitments {
        event-id: event-id,
        user: user,
    })
)

;; Get user actual shift for an event
(define-read-only (get-actual
        (event-id uint)
        (user principal)
    )
    (map-get? actuals {
        event-id: event-id,
        user: user,
    })
)

;; Get user reward for an event
(define-read-only (get-reward
        (event-id uint)
        (user principal)
    )
    (map-get? rewards {
        event-id: event-id,
        user: user,
    })
)

;; Get user balance
(define-read-only (get-balance (user principal))
    (default-to u0 (map-get? balances { user: user }))
)

;; Get admin
(define-read-only (get-admin)
    (var-get admin)
)

;; Get peak window
(define-read-only (get-peak-window (id uint))
    (map-get? peak-windows { id: id })
)

;; Get next event ID
(define-read-only (get-next-event-id)
    (var-get next-event-id)
)

;; Get next window ID
(define-read-only (get-next-window-id)
    (var-get next-window-id)
)

;; Get current prices
(define-read-only (get-prices)
    {
        peak: (var-get peak-price),
        off-peak: (var-get off-peak-price),
    }
)

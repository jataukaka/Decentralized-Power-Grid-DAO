(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-balance (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-proposal-not-active (err u106))
(define-constant err-already-voted (err u107))
(define-constant err-voting-ended (err u108))
(define-constant err-certificate-not-found (err u109))
(define-constant err-invalid-energy-source (err u110))
(define-constant err-certificate-already-retired (err u111))

(define-fungible-token power-token)
(define-fungible-token governance-token)
(define-non-fungible-token energy-certificate uint)

(define-map producers
    principal
    {
        capacity: uint,
        energy-produced: uint,
        reputation: uint,
        is-active: bool,
        registration-block: uint,
    }
)

(define-map consumers
    principal
    {
        energy-consumed: uint,
        credits: uint,
        is-active: bool,
        registration-block: uint,
    }
)

(define-map energy-trades
    uint
    {
        seller: principal,
        buyer: principal,
        amount: uint,
        price-per-unit: uint,
        timestamp: uint,
        status: (string-ascii 10),
    }
)

(define-map proposals
    uint
    {
        proposer: principal,
        title: (string-utf8 100),
        description: (string-utf8 500),
        voting-start: uint,
        voting-end: uint,
        votes-for: uint,
        votes-against: uint,
        executed: bool,
        proposal-type: (string-ascii 20),
    }
)

(define-map votes
    {
        proposal-id: uint,
        voter: principal,
    }
    bool
)

(define-map energy-certificates
    uint
    {
        producer: principal,
        energy-amount: uint,
        energy-source: (string-ascii 20),
        production-date: uint,
        is-retired: bool,
        carbon-offset: uint,
    }
)

(define-data-var next-trade-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var total-energy-produced uint u0)
(define-data-var total-energy-consumed uint u0)
(define-data-var dao-treasury uint u0)
(define-data-var voting-duration uint u1440)
(define-data-var next-certificate-id uint u1)

(define-public (register-producer (capacity uint))
    (let ((caller tx-sender))
        (asserts! (> capacity u0) err-invalid-amount)
        (asserts! (is-none (map-get? producers caller)) err-already-exists)
        (map-set producers caller {
            capacity: capacity,
            energy-produced: u0,
            reputation: u100,
            is-active: true,
            registration-block: stacks-block-height,
        })
        (try! (ft-mint? governance-token u100 caller))
        (ok true)
    )
)

(define-public (register-consumer)
    (let ((caller tx-sender))
        (asserts! (is-none (map-get? consumers caller)) err-already-exists)
        (map-set consumers caller {
            energy-consumed: u0,
            credits: u0,
            is-active: true,
            registration-block: stacks-block-height,
        })
        (try! (ft-mint? governance-token u50 caller))
        (ok true)
    )
)

(define-public (produce-energy (amount uint))
    (let (
            (caller tx-sender)
            (producer-data (unwrap! (map-get? producers caller) err-not-found))
        )
        (asserts! (get is-active producer-data) err-unauthorized)
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (<= amount (get capacity producer-data)) err-invalid-amount)

        (map-set producers caller
            (merge producer-data {
                energy-produced: (+ (get energy-produced producer-data) amount),
                reputation: (+ (get reputation producer-data) (/ amount u10)),
            })
        )

        (try! (ft-mint? power-token amount caller))
        (var-set total-energy-produced (+ (var-get total-energy-produced) amount))
        (ok amount)
    )
)

(define-public (create-energy-trade
        (amount uint)
        (price-per-unit uint)
    )
    (let (
            (caller tx-sender)
            (trade-id (var-get next-trade-id))
            (caller-balance (ft-get-balance power-token caller))
        )
        (asserts! (>= caller-balance amount) err-insufficient-balance)
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (> price-per-unit u0) err-invalid-amount)

        (map-set energy-trades trade-id {
            seller: caller,
            buyer: caller,
            amount: amount,
            price-per-unit: price-per-unit,
            timestamp: stacks-block-height,
            status: "open",
        })

        (var-set next-trade-id (+ trade-id u1))
        (ok trade-id)
    )
)

(define-public (buy-energy (trade-id uint))
    (let (
            (caller tx-sender)
            (trade-data (unwrap! (map-get? energy-trades trade-id) err-not-found))
            (total-cost (* (get amount trade-data) (get price-per-unit trade-data)))
            (seller (get seller trade-data))
        )
        (asserts! (is-eq (get status trade-data) "open") err-unauthorized)
        (asserts! (not (is-eq caller seller)) err-unauthorized)
        (asserts! (>= (stx-get-balance caller) total-cost)
            err-insufficient-balance
        )

        (try! (stx-transfer? total-cost caller seller))
        (try! (ft-transfer? power-token (get amount trade-data) seller caller))

        (map-set energy-trades trade-id
            (merge trade-data {
                buyer: caller,
                status: "completed",
            })
        )

        (match (map-get? consumers caller)
            consumer-data (begin
                (map-set consumers caller
                    (merge consumer-data { energy-consumed: (+ (get energy-consumed consumer-data)
                        (get amount trade-data)
                    ) }
                    ))
                true
            )
            false
        )

        (var-set total-energy-consumed
            (+ (var-get total-energy-consumed) (get amount trade-data))
        )
        (var-set dao-treasury (+ (var-get dao-treasury) (/ total-cost u100)))
        (ok true)
    )
)

(define-public (create-proposal
        (title (string-utf8 100))
        (description (string-utf8 500))
        (proposal-type (string-ascii 20))
    )
    (let (
            (caller tx-sender)
            (proposal-id (var-get next-proposal-id))
            (governance-balance (ft-get-balance governance-token caller))
            (voting-start stacks-block-height)
            (voting-end (+ voting-start (var-get voting-duration)))
        )
        (asserts! (>= governance-balance u10) err-insufficient-balance)

        (map-set proposals proposal-id {
            proposer: caller,
            title: title,
            description: description,
            voting-start: voting-start,
            voting-end: voting-end,
            votes-for: u0,
            votes-against: u0,
            executed: false,
            proposal-type: proposal-type,
        })

        (var-set next-proposal-id (+ proposal-id u1))
        (ok proposal-id)
    )
)

(define-public (vote-on-proposal
        (proposal-id uint)
        (vote-for bool)
    )
    (let (
            (caller tx-sender)
            (proposal-data (unwrap! (map-get? proposals proposal-id) err-not-found))
            (vote-key {
                proposal-id: proposal-id,
                voter: caller,
            })
            (governance-balance (ft-get-balance governance-token caller))
            (current-block stacks-block-height)
        )
        (asserts! (>= current-block (get voting-start proposal-data))
            err-proposal-not-active
        )
        (asserts! (<= current-block (get voting-end proposal-data))
            err-voting-ended
        )
        (asserts! (is-none (map-get? votes vote-key)) err-already-voted)
        (asserts! (> governance-balance u0) err-insufficient-balance)

        (map-set votes vote-key true)

        (if vote-for
            (map-set proposals proposal-id
                (merge proposal-data { votes-for: (+ (get votes-for proposal-data) governance-balance) })
            )
            (map-set proposals proposal-id
                (merge proposal-data { votes-against: (+ (get votes-against proposal-data) governance-balance) })
            )
        )

        (ok true)
    )
)

(define-public (execute-proposal (proposal-id uint))
    (let (
            (proposal-data (unwrap! (map-get? proposals proposal-id) err-not-found))
            (current-block stacks-block-height)
            (total-votes (+ (get votes-for proposal-data) (get votes-against proposal-data)))
        )
        (asserts! (> current-block (get voting-end proposal-data))
            err-voting-ended
        )
        (asserts! (not (get executed proposal-data)) err-unauthorized)
        (asserts!
            (> (get votes-for proposal-data) (get votes-against proposal-data))
            err-unauthorized
        )
        (asserts! (>= total-votes u100) err-insufficient-balance)

        (map-set proposals proposal-id (merge proposal-data { executed: true }))

        (ok true)
    )
)

(define-public (update-producer-status
        (producer principal)
        (is-active bool)
    )
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (match (map-get? producers producer)
            producer-data (begin
                (map-set producers producer
                    (merge producer-data { is-active: is-active })
                )
                (ok true)
            )
            err-not-found
        )
    )
)

(define-public (distribute-rewards)
    (let ((treasury-amount (var-get dao-treasury)))
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> treasury-amount u0) err-insufficient-balance)
        (var-set dao-treasury u0)
        (ok treasury-amount)
    )
)

(define-read-only (get-producer (producer principal))
    (map-get? producers producer)
)

(define-read-only (get-consumer (consumer principal))
    (map-get? consumers consumer)
)

(define-read-only (get-energy-trade (trade-id uint))
    (map-get? energy-trades trade-id)
)

(define-read-only (get-proposal (proposal-id uint))
    (map-get? proposals proposal-id)
)

(define-read-only (get-vote
        (proposal-id uint)
        (voter principal)
    )
    (map-get? votes {
        proposal-id: proposal-id,
        voter: voter,
    })
)

(define-read-only (get-dao-stats)
    {
        total-energy-produced: (var-get total-energy-produced),
        total-energy-consumed: (var-get total-energy-consumed),
        dao-treasury: (var-get dao-treasury),
        next-trade-id: (var-get next-trade-id),
        next-proposal-id: (var-get next-proposal-id),
    }
)

(define-read-only (get-power-token-balance (account principal))
    (ft-get-balance power-token account)
)

(define-read-only (get-governance-token-balance (account principal))
    (ft-get-balance governance-token account)
)

(define-read-only (get-voting-power (account principal))
    (ft-get-balance governance-token account)
)

(define-public (mint-energy-certificate
        (energy-amount uint)
        (energy-source (string-ascii 20))
        (carbon-offset uint)
    )
    (let (
            (caller tx-sender)
            (producer-data (unwrap! (map-get? producers caller) err-not-found))
            (certificate-id (var-get next-certificate-id))
        )
        (asserts! (get is-active producer-data) err-unauthorized)
        (asserts! (> energy-amount u0) err-invalid-amount)
        (asserts! (> (len energy-source) u0) err-invalid-energy-source)
        (asserts! (<= energy-amount (get energy-produced producer-data))
            err-insufficient-balance
        )

        (try! (nft-mint? energy-certificate certificate-id caller))

        (map-set energy-certificates certificate-id {
            producer: caller,
            energy-amount: energy-amount,
            energy-source: energy-source,
            production-date: stacks-block-height,
            is-retired: false,
            carbon-offset: carbon-offset,
        })

        (var-set next-certificate-id (+ certificate-id u1))
        (ok certificate-id)
    )
)

(define-public (transfer-energy-certificate
        (certificate-id uint)
        (recipient principal)
    )
    (let (
            (caller tx-sender)
            (certificate-data (unwrap! (map-get? energy-certificates certificate-id)
                err-certificate-not-found
            ))
        )
        (asserts! (not (get is-retired certificate-data))
            err-certificate-already-retired
        )
        (try! (nft-transfer? energy-certificate certificate-id caller recipient))
        (ok true)
    )
)

(define-public (retire-energy-certificate (certificate-id uint))
    (let (
            (caller tx-sender)
            (certificate-data (unwrap! (map-get? energy-certificates certificate-id)
                err-certificate-not-found
            ))
            (certificate-owner (unwrap! (nft-get-owner? energy-certificate certificate-id)
                err-certificate-not-found
            ))
        )
        (asserts! (is-eq caller certificate-owner) err-unauthorized)
        (asserts! (not (get is-retired certificate-data))
            err-certificate-already-retired
        )

        (map-set energy-certificates certificate-id
            (merge certificate-data { is-retired: true })
        )
        (ok true)
    )
)

(define-read-only (get-energy-certificate (certificate-id uint))
    (map-get? energy-certificates certificate-id)
)

(define-read-only (get-certificate-owner (certificate-id uint))
    (nft-get-owner? energy-certificate certificate-id)
)

(define-read-only (verify-certificate-authenticity (certificate-id uint))
    (match (map-get? energy-certificates certificate-id)
        certificate-data (some {
            is-valid: (and
                (> (get energy-amount certificate-data) u0)
                (> (len (get energy-source certificate-data)) u0)
            ),
            producer: (get producer certificate-data),
            energy-source: (get energy-source certificate-data),
            is-retired: (get is-retired certificate-data),
        })
        none
    )
)

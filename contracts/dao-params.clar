(define-data-var bootstrapped bool false)
(define-data-var admin principal tx-sender)
(define-map uint-params
    { key: (string-utf8 32) }
    { value: uint }
)
(define-map bool-params
    { key: (string-utf8 32) }
    { value: bool }
)
(define-map principal-params
    { key: (string-utf8 32) }
    { value: principal }
)
(define-constant version "1.0.0")
(define-constant err-unauthorized (err u401))
(define-constant err-already-bootstrapped (err u409))
(define-public (bootstrap)
    (begin
        (asserts! (not (var-get bootstrapped)) err-already-bootstrapped)
        (var-set admin tx-sender)
        (var-set bootstrapped true)
        (ok true)
    )
)
(define-read-only (get-admin)
    (var-get admin)
)
(define-read-only (is-bootstrapped)
    (var-get bootstrapped)
)
(define-read-only (get-version)
    version
)
(define-public (set-admin (new-admin principal))
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) err-unauthorized)
        (var-set admin new-admin)
        (ok true)
    )
)
(define-public (set-uint
        (key (string-utf8 32))
        (value uint)
    )
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) err-unauthorized)
        (map-set uint-params { key: key } { value: value })
        (ok true)
    )
)
(define-read-only (get-uint (key (string-utf8 32)))
    (match (map-get? uint-params { key: key })
        entry (some (get value entry))
        none
    )
)
(define-public (set-bool
        (key (string-utf8 32))
        (value bool)
    )
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) err-unauthorized)
        (map-set bool-params { key: key } { value: value })
        (ok true)
    )
)
(define-read-only (get-bool (key (string-utf8 32)))
    (match (map-get? bool-params { key: key })
        entry (some (get value entry))
        none
    )
)
(define-public (set-principal
        (key (string-utf8 32))
        (value principal)
    )
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) err-unauthorized)
        (map-set principal-params { key: key } { value: value })
        (ok true)
    )
)
(define-read-only (get-principal (key (string-utf8 32)))
    (match (map-get? principal-params { key: key })
        entry (some (get value entry))
        none
    )
)

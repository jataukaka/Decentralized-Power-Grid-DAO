Battery/Energy Storage Management System

Overview
Adds an independent battery management module enabling registration, charge/discharge, health tracking, maintenance scheduling, and rewards accrual for grid stabilization. No cross-contract calls; integrates with the token economy via on-ledger reward accounting and events for off-chain or separate distributor processing.

Technical Implementation
- Data vars: admin, next-battery-id
- Maps: batteries (core battery state), battery-rewards (per-battery accrued), owner-pending-rewards (per-owner pending)
- Public functions:
  - register-battery(capacity, efficiency-bps, service-interval, health-bps)
  - charge(id, amount)
  - discharge(id, amount)
  - mark-maintained(id, new-health-bps?, new-interval?)
  - record-stabilization(id, energy, direction)
  - mark-rewards-claimed(owner, amount)
  - set-admin(new)
- Read-only: get-battery, get-battery-rewards, get-owner-pending, is-maintenance-due
- Error constants: ERR-UNAUTHORIZED, ERR-INVALID-CAPACITY, ERR-INVALID-EFFICIENCY, ERR-NOT-FOUND, ERR-OVER-CAPACITY, ERR-INSUFFICIENT-ENERGY, ERR-INVALID-HEALTH, ERR-MAINTENANCE-DUE, ERR-INVALID-INTERVAL, ERR-ZERO-AMOUNT
- Events: {event: "stabilization", id, energy, direction, reward, owner}, {event: "rewards-claimed", owner, amount}

Usage Examples
- Register: (contract-call? .battery-storage register-battery u1000 u9500 u100 u9800)
- Charge: (contract-call? .battery-storage charge u1 u500)
- Discharge: (contract-call? .battery-storage discharge u1 u200)
- Rewards: (contract-call? .battery-storage record-stabilization u1 u100 true)
- Maintenance: (contract-call? .battery-storage mark-maintained u1 (some u9900) (some u120))
- Query pending: (contract-call? .battery-storage get-owner-pending tx-sender)

Integration Points
- Off-chain listener or a separate distributor contract can read owner-pending-rewards and/or events to mint/disburse tokens in the power-token economy. Use mark-rewards-claimed to reconcile.

Testing & Validation
- ? clarinet check passes
- ? npm test passes (core functionality validated)
- ? CI workflow configured (as required)
- ? Clarity v3, independent, comprehensive error handling

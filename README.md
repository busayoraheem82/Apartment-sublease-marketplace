# Apartment Sublease Marketplace

## Overview

The Apartment Sublease Marketplace is a blockchain-based rental platform enabling secure sublet agreements with landlord approval, credit checks, and payment processing. This smart contract coordinates sublease requests, verifies approvals, escrow payments, and manages dispute resolution.

## Purpose

This system addresses trust and compliance challenges in subleasing by:
- Requiring landlord approval before sublease activation
- Recording identity/credit-check references
- Holding rent payments in escrow until conditions are met
- Enforcing agreement terms and deadlines
- Providing transparent dispute workflows

## Features

- Sublease request lifecycle (draft → submitted → approved → active → completed/cancelled)
- Landlord approval verification on-chain
- Credit/identity check references (hashes or external ids)
- Escrowed rent deposits and scheduled payments
- Dispute creation and resolution with outcomes
- Audit trails for all key events

## Contract

Core contract: `sublease-coordinator`
- Create and update sublease requests
- Submit for landlord review and record landlord approvals
- Configure payment schedules and deposit requirements
- Accept tenant payments and release to lister upon conditions
- Open and resolve disputes with outcomes

## Development

```bash
clarinet check
clarinet console
clarinet contract new sublease-coordinator
```

## Security

- All state changes gated by role (lister, tenant, landlord)
- Funds flow guarded by explicit states
- Immutable audit events for compliance

## License

MIT

# Decentralized Mental Health Support Network

A decentralized platform enabling privacy-preserving, transparent, and trust-minimized mental health session coordination and credit management on the Stacks blockchain using Clarity.

## Overview

This repository contains a Clarinet workspace for two Clarity smart contracts:

- session-validator: Records and validates mental health support sessions between participants (clients and providers).
- support-credits: Issues, transfers, and redeems support credits used to compensate providers.

The goal is to provide a minimal, clean, and auditable baseline implementation with no cross-contract calls and no trait usage, suitable for local development and iteration.

## Features

- Deterministic session lifecycle: schedule -> complete -> finalize.
- Provider registration and client enrollment lists.
- Support credits with mint/burn/transfer functions.
- Read-only views for balances, session data, and provider/client registries.
- Straightforward data types, no external dependencies.

## Project Structure

- contracts/
  - session-validator.clar
  - support-credits.clar
- settings/
  - Devnet.toml, Testnet.toml, Mainnet.toml
- Clarinet.toml, package.json, vitest.config.js, tsconfig.json

## Development

1. Install prerequisites:
   - Node.js LTS
   - Clarinet (via npm or binary)
   - Git and GitHub CLI

2. Set up the workspace:
   ```bash
   echo "y" | clarinet new decentralized-mental-health-support-network
   ```

3. Create contracts:
   ```bash
   clarinet contract new session-validator
   clarinet contract new support-credits
   ```

4. Check syntax:
   ```bash
   clarinet check
   ```

## Contracts

### session-validator
- Register providers, enroll clients.
- Create session records keyed by an integer session-id.
- Mark completion and finalization.
- Read-only queries to inspect sessions, providers, and clients.

### support-credits
- Fungible-like internal credit accounting (not SIP-010).
- Controlled minting/burning and safe transfers.
- Balance lookup and total supply view.

## Testing

- Use `clarinet check` for static checks.
- Optionally add tests under `tests/` using vitest.

## Security Notes

- No cross-contract calls or traits used by design.
- Keep private keys and secrets out of the repository.
- Review and expand access controls as requirements evolve.

## License

MIT

# Add session and credits contracts

This PR introduces two Clarity contracts for the decentralized mental health support network:

- session-validator: Manages session lifecycle (schedule, start, complete, cancel, finalize), provider registry, client enrollment, and ratings.
- support-credits: Implements internal credits for compensation with mint, burn, transfer, and allowance flows. Includes admin controls and read-only views.

## Summary

- Adds two self-contained contracts with no cross-contract calls or trait usage.
- Includes data maps, public and read-only functions, admin controls, and basic accounting.
- Passes `clarinet check` with warnings only (unchecked-data), which are acceptable for this baseline.

## Testing Instructions

1. Run static checks:
   ```bash
   clarinet check
   ```
2. Inspect contracts under `contracts/`.
3. Optionally set up tests under `tests/` and run:
   ```bash
   npm install
   npm test
   ```

## Deployment Notes

- No external dependencies.
- Configure settings in `settings/*.toml` for your network.

## Checklist

- [x] Contracts compile (clarinet check)
- [x] No cross-contract calls
- [x] Uses .clar files only
- [x] README updated

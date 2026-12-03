# foundry-invariant-starter

A small, complete Foundry invariant lab: a bounded handler, three accounting invariants, and a deterministic replay you can shrink.

Most invariant examples are either a toy counter or a full protocol with dozens of contracts. This one sits in between. It models a Synthetix-style staking pool with time-boxed reward emission, then checks the invariants that usually break first: total stake accounting, reward solvency, and over-withdraw.

## Quick start

```bash
git clone --recursive https://github.com/moonsc112-afk/foundry-invariant-starter.git
cd foundry-invariant-starter
forge test
```

If you cloned without `--recursive`:

```bash
forge install foundry-rs/forge-std
forge test
```

`forge-std` is vendored under `lib/`, so the repo also works as a plain clone.

## What it checks

| Invariant | What must hold |
|---|---|
| `invariant_totalStakedMatchesBalances` | `pool.totalStaked() == sum(pool.balanceOf(actor))` for every actor |
| `invariant_rewardTokenSolvent` | `sum(pool.earned(actor)) <= rewardToken.balanceOf(pool)` |
| `invariant_noOverWithdraw` | `pool.balanceOf(actor) == handler.deposited(actor) - handler.withdrawn(actor)` |

The default campaign runs 256 sequences at depth 64, so 16,384 calls. Five selectors cover the interesting surface: stake, withdraw, claim, notifyReward, and advanceTime.

## Layout

```text
src/MockToken.sol           minimal ERC20
src/StakingPool.sol         staking and reward accounting
test/StakingHandler.sol     bounded actions for the fuzzer
test/StakingInvariant.t.sol invariants and the replay
foundry.toml                solc, optimizer, invariant runs
```

## Sample output

```text
$ forge test
Ran 2 tests for test/StakingInvariant.t.sol:StakingInvariantTest
[PASS]
StakingInvariantTest invariants:
[PASS] invariant_noOverWithdraw
[PASS] invariant_rewardTokenSolvent
[PASS] invariant_totalStakedMatchesBalances
 StakingInvariantTest invariants (runs: 256, calls: 16384, reverts: 0)

[PASS] test_deterministic_replay() (gas: 5305758)
Suite result: ok. 2 passed; 0 failed; 0 skipped; finished in 13.90s

$ forge test --match-test test_deterministic_replay -vv
[PASS] test_deterministic_replay() (gas: 5305758)
  totalStaked: 47552999999999999954658
  sumEarned: 554867219986661244931
  totalClaimed: 16468942875609376179534
  poolRewardBalance: 139685057124390623820444
```

The selector table is omitted here. It shows one row per handler function with call, revert, and discard counts.

## How to adapt it

1. Replace `StakingPool` with the target. Keep `StakingHandler` as the only contract the fuzzer calls.
2. Track deposits, withdrawals, and claims in the handler. That ledger is what makes `invariant_noOverWithdraw` possible.
3. Add one selector per handler function in `setUp`. Without `targetSelector`, the fuzzer will also call inherited `Test` helpers.
4. Start at 64 runs and 32 depth for speed, then raise to 256 and 64 or more once the invariants are stable.
5. When an invariant fails, take the call sequence from Foundry's output, paste it into `test_deterministic_replay`, and shrink it by hand until it is readable.

## Design notes

- **Time-boxed rewards.** `periodFinish` caps emission, so the solvency invariant is meaningful even when the handler warps time past the reward period.
- **Handler ledger.** `deposited`, `withdrawn`, and `claimed` are updated after each successful action. If the target reverts, the whole handler call reverts and the ledger stays consistent.
- **Fail on revert is off.** The fuzzer will produce zero-balance withdrawals. The handler returns early instead of reverting, which keeps the campaign focused on state transitions.
- **Deterministic replay.** The replay uses a fixed LCG, not a fuzzer seed. It is not a minimized counterexample. It is a readable sequence that exercises every handler function and prints the final ledger.

## Limitations

- The target is a toy staking pool, not a production protocol. The point is the harness shape.
- A bug in the handler can hide a bug in the target. Keep the handler small and review the ledger updates.
- The replay is one sequence. For a real failure, use Foundry's shrinking output first.
- The repo vendors `forge-std` 1.9.7. Update it with `forge update` if you use a different Foundry version.

## License

MIT. See [LICENSE](LICENSE).

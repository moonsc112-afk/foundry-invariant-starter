// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {MockToken} from "../src/MockToken.sol";
import {StakingPool} from "../src/StakingPool.sol";
import {StakingHandler} from "./StakingHandler.sol";

contract StakingInvariantTest is Test {
    MockToken internal stakeToken;
    MockToken internal rewardToken;
    StakingPool internal pool;
    StakingHandler internal handler;
    address[] internal actors;

    function setUp() public {
        stakeToken = new MockToken("Stake", "STK");
        rewardToken = new MockToken("Reward", "RWD");
        pool = new StakingPool(address(stakeToken), address(rewardToken));

        actors.push(address(0xA11CE));
        actors.push(address(0xB0B));
        actors.push(address(0xCA11));
        actors.push(address(0xD00D));

        handler = new StakingHandler(pool, stakeToken, rewardToken, actors);

        rewardToken.mint(address(handler), 1_000_000e18);
        vm.prank(address(handler));
        rewardToken.approve(address(pool), type(uint256).max);
        vm.prank(address(handler));
        pool.notifyRewardAmount(100_000e18);

        bytes4[] memory selectors = new bytes4[](5);
        selectors[0] = StakingHandler.stake.selector;
        selectors[1] = StakingHandler.withdraw.selector;
        selectors[2] = StakingHandler.claim.selector;
        selectors[3] = StakingHandler.notifyReward.selector;
        selectors[4] = StakingHandler.advanceTime.selector;
        targetSelector(FuzzSelector({addr: address(handler), selectors: selectors}));
        targetContract(address(handler));
    }

    /// @notice The pool's totalStaked must equal the sum of every actor balance.
    function invariant_totalStakedMatchesBalances() public view {
        uint256 sum;
        for (uint256 i = 0; i < actors.length; i++) {
            sum += pool.balanceOf(actors[i]);
        }
        assertEq(pool.totalStaked(), sum, "totalStaked != sum(balances)");
    }

    /// @notice Every unit of earned reward must be covered by the pool balance.
    function invariant_rewardTokenSolvent() public view {
        uint256 owed;
        for (uint256 i = 0; i < actors.length; i++) {
            owed += pool.earned(actors[i]);
        }
        assertLe(owed, rewardToken.balanceOf(address(pool)), "earned > reward balance");
    }

    /// @notice No actor can withdraw more than they deposited.
    function invariant_noOverWithdraw() public view {
        for (uint256 i = 0; i < actors.length; i++) {
            address actor = actors[i];
            assertEq(
                pool.balanceOf(actor),
                handler.deposited(actor) - handler.withdrawn(actor),
                "balance != deposited - withdrawn"
            );
        }
    }

    /// @notice A fixed 60-operation sequence, useful as a readable replay when a
    ///         campaign fails. If an invariant breaks under fuzzing, reproduce it
    ///         here first, then shrink it by hand.
    function test_deterministic_replay() public {
        uint256 seed = 12345;
        for (uint256 i = 0; i < 60; i++) {
            seed = (seed * 1103515245 + 12345) & 0xffffffff;
            uint256 action = seed % 5;
            uint256 actorSeed = seed >> 8;
            uint256 amount = (seed >> 16) + 1;

            if (action == 0) {
                handler.stake(actorSeed, amount * 1e18);
            } else if (action == 1) {
                handler.withdraw(actorSeed, amount * 1e18);
            } else if (action == 2) {
                handler.claim(actorSeed);
            } else if (action == 3) {
                handler.notifyReward(amount * 1e18);
            } else {
                handler.advanceTime(amount);
            }
        }

        uint256 sumBalances;
        uint256 sumEarned;
        for (uint256 i = 0; i < actors.length; i++) {
            sumBalances += pool.balanceOf(actors[i]);
            sumEarned += pool.earned(actors[i]);
        }

        assertGt(pool.totalStaked(), 0, "no stake");
        assertGt(handler.totalClaimed(), 0, "no claim");
        assertEq(pool.totalStaked(), sumBalances, "totalStaked != sum(balances)");
        assertLe(sumEarned, rewardToken.balanceOf(address(pool)), "earned > reward balance");

        emit log_named_uint("totalStaked", pool.totalStaked());
        emit log_named_uint("sumEarned", sumEarned);
        emit log_named_uint("totalClaimed", handler.totalClaimed());
        emit log_named_uint("poolRewardBalance", rewardToken.balanceOf(address(pool)));
    }
}

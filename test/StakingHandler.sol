// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {MockToken} from "../src/MockToken.sol";
import {StakingPool} from "../src/StakingPool.sol";

/// @notice Bounded actions for the invariant fuzzer. Every function maps a fuzz
///         input to one real operation on the pool, so the campaign explores
///         stake, withdraw, claim, reward funding, and time.
contract StakingHandler is Test {
    StakingPool public immutable pool;
    MockToken public immutable stakeToken;
    MockToken public immutable rewardToken;
    address[] public actors;

    mapping(address => uint256) public deposited;
    mapping(address => uint256) public withdrawn;
    mapping(address => uint256) public claimed;

    constructor(StakingPool pool_, MockToken stakeToken_, MockToken rewardToken_, address[] memory actors_) {
        pool = pool_;
        stakeToken = stakeToken_;
        rewardToken = rewardToken_;
        for (uint256 i = 0; i < actors_.length; i++) {
            actors.push(actors_[i]);
        }
    }

    function actorCount() external view returns (uint256) {
        return actors.length;
    }

    function totalClaimed() external view returns (uint256 total) {
        for (uint256 i = 0; i < actors.length; i++) {
            total += claimed[actors[i]];
        }
    }

    function stake(uint256 actorSeed, uint256 amount) external {
        address actor = actors[actorSeed % actors.length];
        amount = bound(amount, 1e18, 10_000e18);
        stakeToken.mint(actor, amount);
        vm.startPrank(actor);
        stakeToken.approve(address(pool), amount);
        pool.stake(amount);
        vm.stopPrank();
        deposited[actor] += amount;
    }

    function withdraw(uint256 actorSeed, uint256 amount) external {
        address actor = actors[actorSeed % actors.length];
        uint256 balance = pool.balanceOf(actor);
        if (balance == 0) return;
        amount = bound(amount, 1, balance);
        vm.prank(actor);
        pool.withdraw(amount);
        withdrawn[actor] += amount;
    }

    function claim(uint256 actorSeed) external {
        address actor = actors[actorSeed % actors.length];
        uint256 before = rewardToken.balanceOf(actor);
        vm.prank(actor);
        pool.claim();
        claimed[actor] += rewardToken.balanceOf(actor) - before;
    }

    function notifyReward(uint256 amount) external {
        amount = bound(amount, 1_000e18, 10_000e18);
        rewardToken.mint(address(this), amount);
        rewardToken.approve(address(pool), amount);
        pool.notifyRewardAmount(amount);
    }

    function advanceTime(uint256 seconds_) external {
        vm.warp(block.timestamp + bound(seconds_, 1, 1 days));
    }
}

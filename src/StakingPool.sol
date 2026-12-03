// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IERC20Like {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

/// @notice A small Synthetix-style staking pool with time-boxed reward emission.
/// @dev The pool is intentionally simple. It exists to give an invariant harness
///      something with real accounting to check, not to be a production contract.
contract StakingPool {
    IERC20Like public immutable stakeToken;
    IERC20Like public immutable rewardToken;

    uint256 public constant PRECISION = 1e18;
    uint256 public constant REWARD_PERIOD = 30 days;

    uint256 public totalStaked;
    mapping(address => uint256) public balanceOf;

    uint256 public rewardRate;
    uint256 public lastUpdate;
    uint256 public periodFinish;
    uint256 public rewardPerTokenStored;
    mapping(address => uint256) public userRewardPerTokenPaid;
    mapping(address => uint256) public rewards;

    constructor(address stakeToken_, address rewardToken_) {
        stakeToken = IERC20Like(stakeToken_);
        rewardToken = IERC20Like(rewardToken_);
    }

    function rewardPerToken() public view returns (uint256) {
        if (totalStaked == 0) return rewardPerTokenStored;
        uint256 lastTime = block.timestamp < periodFinish ? block.timestamp : periodFinish;
        if (lastTime <= lastUpdate) return rewardPerTokenStored;
        return rewardPerTokenStored + ((lastTime - lastUpdate) * rewardRate * PRECISION) / totalStaked;
    }

    function earned(address account) public view returns (uint256) {
        return
            rewards[account] + (balanceOf[account] * (rewardPerToken() - userRewardPerTokenPaid[account])) / PRECISION;
    }

    function stake(uint256 amount) external {
        require(amount > 0, "zero amount");
        _updateReward(msg.sender);
        require(stakeToken.transferFrom(msg.sender, address(this), amount), "transferFrom");
        balanceOf[msg.sender] += amount;
        totalStaked += amount;
    }

    function withdraw(uint256 amount) external {
        require(amount > 0, "zero amount");
        require(amount <= balanceOf[msg.sender], "balance");
        _updateReward(msg.sender);
        balanceOf[msg.sender] -= amount;
        totalStaked -= amount;
        require(stakeToken.transfer(msg.sender, amount), "transfer");
    }

    function claim() external {
        _updateReward(msg.sender);
        uint256 reward = rewards[msg.sender];
        if (reward > 0) {
            rewards[msg.sender] = 0;
            require(rewardToken.transfer(msg.sender, reward), "transfer");
        }
    }

    function notifyRewardAmount(uint256 amount) external {
        require(amount > 0, "zero amount");
        _updateReward(address(0));
        require(rewardToken.transferFrom(msg.sender, address(this), amount), "transferFrom");

        if (block.timestamp >= periodFinish) {
            rewardRate = amount / REWARD_PERIOD;
        } else {
            uint256 remaining = periodFinish - block.timestamp;
            uint256 leftover = remaining * rewardRate;
            rewardRate = (amount + leftover) / REWARD_PERIOD;
        }
        lastUpdate = block.timestamp;
        periodFinish = block.timestamp + REWARD_PERIOD;
    }

    function _updateReward(address account) internal {
        rewardPerTokenStored = rewardPerToken();
        lastUpdate = block.timestamp;
        if (account != address(0)) {
            rewards[account] = earned(account);
            userRewardPerTokenPaid[account] = rewardPerTokenStored;
        }
    }
}

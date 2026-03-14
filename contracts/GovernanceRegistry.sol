// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/Counters.sol";

/**
 * @title GovernanceRegistry
 * @dev AI 治理代理注册和管理
 */
contract GovernanceRegistry is AccessControl {
    using SafeERC20 for IERC20;
    using Counters for Counters.Counter;

    bytes32 public constant AGENT_ROLE = keccak256("AGENT_ROLE");
    bytes32 public constant ADMIN_ROLE = keccak256("ADMIN_ROLE");

    // 投票类型
    enum VoteType {
        AGAINST,
        FOR,
        ABSTAIN
    }

    // Agent 结构
    struct Agent {
        uint256 id;
        string name;
        address owner;
        string strategy;
        address votingContract;
        uint256 totalDelegated;
        uint256 totalVotes;
        uint256 correctVotes;
        bool active;
        uint256 createdAt;
    }

    // 委托结构
    struct Delegation {
        address delegator;
        uint256 agentId;
        uint256 amount;
        uint256 delegatedAt;
    }

    // 投票记录
    struct VoteRecord {
        uint256 proposalId;
        uint256 agentId;
        VoteType support;
        uint256 votingPower;
        uint256 timestamp;
    }

    // 状态变量
    mapping(uint256 => Agent) public agents;
    mapping(address => uint256) public ownerToAgent;
    mapping(uint256 => mapping(address => uint256)) public delegations;
    mapping(uint256 => address[]) public agentDelegators;
    mapping(uint256 => VoteRecord[]) public agentVotes;

    Counters.Counter private _agentId;

    IERC20 public governanceToken;
    uint256 public minDelegation = 100 * 10**18; // 最小委托

    // 事件
    event AgentRegistered(uint256 indexed agentId, string name, address owner);
    event AgentDeactivated(uint256 indexed agentId);
    event Delegated(uint256 indexed agentId, address indexed delegator, uint256 amount);
    event Undelegated(uint256 indexed agentId, address indexed delegator, uint256 amount);
    event VoteExecuted(uint256 indexed agentId, uint256 indexed proposalId, VoteType support, uint256 votingPower);
    event RewardsDistributed(uint256 indexed agentId, uint256 totalAmount);

    constructor(address _governanceToken, address _admin) {
        governanceToken = IERC20(_governanceToken);
        _grantRole(DEFAULT_ADMIN_ROLE, _admin);
        _grantRole(ADMIN_ROLE, _admin);
    }

    /**
     * @dev 注册 Agent
     */
    function registerAgent(
        string calldata _name,
        string calldata _strategy,
        address _votingContract
    ) external returns (uint256) {
        require(ownerToAgent[msg.sender] == 0, "Already registered");

        _agentId.increment();
        uint256 agentId = _agentId.current();

        agents[agentId] = Agent({
            id: agentId,
            name: _name,
            owner: msg.sender,
            strategy: _strategy,
            votingContract: _votingContract,
            totalDelegated: 0,
            totalVotes: 0,
            correctVotes: 0,
            active: true,
            createdAt: block.timestamp
        });

        ownerToAgent[msg.sender] = agentId;

        emit AgentRegistered(agentId, _name, msg.sender);

        return agentId;
    }

    /**
     * @dev 委托投票权
     */
    function delegate(uint256 _agentId, uint256 _amount) external {
        Agent storage agent = agents[_agentId];
        require(agent.active, "Agent not active");
        require(_amount >= minDelegation, "Below minimum");

        // 转移代币
        governanceToken.safeTransferFrom(msg.sender, address(this), _amount);

        // 更新委托
        if (delegations[_agentId][msg.sender] == 0) {
            agentDelegators[_agentId].push(msg.sender);
        }
        delegations[_agentId][msg.sender] += _amount;
        agent.totalDelegated += _amount;

        emit Delegated(_agentId, msg.sender, _amount);
    }

    /**
     * @dev 取消委托
     */
    function undelegate(uint256 _agentId, uint256 _amount) external {
        require(delegations[_agentId][msg.sender] >= _amount, "Insufficient delegation");

        Agent storage agent = agents[_agentId];
        delegations[_agentId][msg.sender] -= _amount;
        agent.totalDelegated -= _amount;

        // 返还代币
        governanceToken.safeTransfer(msg.sender, _amount);

        emit Undelegated(_agentId, msg.sender, _amount);
    }

    /**
     * @dev 执行投票
     */
    function executeVote(
        uint256 _agentId,
        uint256 _proposalId,
        VoteType _support,
        bytes calldata /* _signature */
    ) external {
        Agent storage agent = agents[_agentId];
        require(agent.active, "Agent not active");
        require(agent.owner == msg.sender || hasRole(AGENT_ROLE, msg.sender), "Not authorized");

        uint256 votingPower = agent.totalDelegated;

        // 记录投票
        agentVotes[_agentId].push(VoteRecord({
            proposalId: _proposalId,
            agentId: _agentId,
            support: _support,
            votingPower: votingPower,
            timestamp: block.timestamp
        }));

        agent.totalVotes++;

        // 实际调用 DAO 投票合约（简化）
        // IGovernor(agent.votingContract).castVote(_proposalId, uint8(_support));

        emit VoteExecuted(_agentId, _proposalId, _support, votingPower);
    }

    /**
     * @dev 分配奖励
     */
    function distributeRewards(
        uint256 _agentId,
        uint256 _totalReward
    ) external onlyRole(ADMIN_ROLE) {
        Agent storage agent = agents[_agentId];
        require(agent.totalDelegated > 0, "No delegations");

        governanceToken.safeTransferFrom(msg.sender, address(this), _totalReward);

        address[] storage delegators = agentDelegators[_agentId];
        
        for (uint256 i = 0; i < delegators.length; i++) {
            address delegator = delegators[i];
            uint256 delegation = delegations[_agentId][delegator];
            uint256 share = (delegation * _totalReward) / agent.totalDelegated;
            
            governanceToken.safeTransfer(delegator, share);
        }

        emit RewardsDistributed(_agentId, _totalReward);
    }

    /**
     * @dev 停用 Agent
     */
    function deactivateAgent(uint256 _agentId) external {
        Agent storage agent = agents[_agentId];
        require(agent.owner == msg.sender || hasRole(ADMIN_ROLE, msg.sender), "Not authorized");
        
        agent.active = false;
        emit AgentDeactivated(_agentId);
    }

    /**
     * @dev 获取 Agent 信息
     */
    function getAgent(uint256 _agentId) external view returns (Agent memory) {
        return agents[_agentId];
    }

    /**
     * @dev 获取投票记录
     */
    function getVoteHistory(uint256 _agentId) external view returns (VoteRecord[] memory) {
        return agentVotes[_agentId];
    }

    /**
     * @dev 获取委托人列表
     */
    function getDelegators(uint256 _agentId) external view returns (address[] memory) {
        return agentDelegators[_agentId];
    }

    /**
     * @dev 获取 Agent 统计
     */
    function getAgentStats(uint256 _agentId) external view returns (
        uint256 totalDelegated,
        uint256 totalVotes,
        uint256 delegatorCount,
        uint256 accuracy
    ) {
        Agent storage agent = agents[_agentId];
        totalDelegated = agent.totalDelegated;
        totalVotes = agent.totalVotes;
        delegatorCount = agentDelegators[_agentId].length;
        accuracy = agent.totalVotes > 0 ? (agent.correctVotes * 100) / agent.totalVotes : 0;
    }

    // 管理函数
    function setMinDelegation(uint256 _min) external onlyRole(ADMIN_ROLE) {
        minDelegation = _min;
    }
}

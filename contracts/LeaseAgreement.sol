// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/math/SafeMath.sol";

/**
 * @title LeaseAgreement with Fractionalized Deposit Funding
 * @dev Supports high-value commercial leases by allowing multiple users to pool funds for a single security deposit
 * @author LeaseFlow Protocol
 */
contract LeaseAgreement is ReentrancyGuard, Ownable {
    using SafeMath for uint256;

    // Enums for lease states
    enum LeaseState { Pending, Pending_Funding, Active, Terminated, Expired }

    // Structs
    struct Funder {
        address pubkey;
        uint256 targetAmount;
        uint256 depositedAmount;
        uint256 contributionPercentage; // In basis points (10000 = 100%)
        bool hasDeposited;
        bool hasSigned;
    }

    struct Lease {
        uint256 id;
        address lesseePubkey; // Primary leaseholder
        address lessorPubkey; // Property owner
        uint256 totalDepositRequired;
        uint256 currentDeposit;
        uint256 leaseStartTime;
        uint256 leaseEndTime;
        uint256 fundingDeadline;
        LeaseState state;
        uint256 funderCount;
        mapping(address => Funder) funders;
        address[] funderAddresses;
    }

    // Mappings
    mapping(uint256 => Lease) public leases;
    mapping(address => uint256[]) public userLeases;
    
    // State variables
    uint256 public leaseCounter;
    uint256 public constant FUNDING_TIMEOUT = 7 days; // 7 days to complete funding
    uint256 public constant BASIS_POINTS = 10000; // For percentage calculations
    
    // Events
    event LeaseInitialized(
        uint256 indexed leaseId,
        address indexed lesseePubkey,
        address indexed lessorPubkey,
        uint256 totalDepositRequired,
        uint256 fundingDeadline
    );
    
    event FractionalDepositSecured(
        uint256 indexed leaseId,
        uint256 funderCount,
        uint256 totalAmount,
        uint256[] contributionPercentages
    );
    
    event FunderContribution(
        uint256 indexed leaseId,
        address indexed funder,
        uint256 amount,
        uint256 cumulativeDeposit
    );
    
    event LeaseActivated(
        uint256 indexed leaseId,
        uint256 activationTime
    );
    
    event LeaseTerminated(
        uint256 indexed leaseId,
        uint256 terminationTime
    );
    
    event RefundProcessed(
        uint256 indexed leaseId,
        address indexed funder,
        uint256 refundAmount
    );

    // Modifiers
    modifier onlyLeaseLessor(uint256 _leaseId) {
        require(
            leases[_leaseId].lessorPubkey == msg.sender,
            "Only lessor can perform this action"
        );
        _;
    }
    
    modifier onlyLeaseParticipant(uint256 _leaseId) {
        require(
            leases[_leaseId].lesseePubkey == msg.sender ||
            leases[_leaseId].funders[msg.sender].pubkey != address(0),
            "Only lease participants can perform this action"
        );
        _;
    }
    
    modifier validLease(uint256 _leaseId) {
        require(_leaseId < leaseCounter, "Invalid lease ID");
        _;
    }
    
    modifier inState(uint256 _leaseId, LeaseState _state) {
        require(leases[_leaseId].state == _state, "Lease not in required state");
        _;
    }

    constructor() Ownable(msg.sender) {
        leaseCounter = 0;
    }

    /**
     * @dev Initialize a new lease with fractional deposit funding
     * @param _lesseePubkey Primary leaseholder address
     * @param _lessorPubkey Property owner address
     * @param _totalDepositRequired Total security deposit amount
     * @param _leaseDuration Duration of lease in seconds
     * @param _funderPubkeys Array of co-signer addresses
     * @param _funderAmounts Array of target amounts for each co-signer
     */
    function initializeLease(
        address _lesseePubkey,
        address _lessorPubkey,
        uint256 _totalDepositRequired,
        uint256 _leaseDuration,
        address[] memory _funderPubkeys,
        uint256[] memory _funderAmounts
    ) external returns (uint256) {
        require(_lesseePubkey != address(0), "Invalid lessee address");
        require(_lessorPubkey != address(0), "Invalid lessor address");
        require(_totalDepositRequired > 0, "Deposit must be > 0");
        require(_leaseDuration > 0, "Duration must be > 0");
        require(_funderPubkeys.length == _funderAmounts.length, "Array length mismatch");
        
        // Validate that the sum of funder amounts equals total deposit
        uint256 totalFunderAmounts = 0;
        for (uint256 i = 0; i < _funderAmounts.length; i++) {
            require(_funderPubkeys[i] != address(0), "Invalid funder address");
            require(_funderAmounts[i] > 0, "Funder amount must be > 0");
            totalFunderAmounts = totalFunderAmounts.add(_funderAmounts[i]);
        }
        require(totalFunderAmounts == _totalDepositRequired, "Amounts must equal total deposit");
        
        uint256 leaseId = leaseCounter++;
        
        // Create lease
        Lease storage lease = leases[leaseId];
        lease.id = leaseId;
        lease.lesseePubkey = _lesseePubkey;
        lease.lessorPubkey = _lessorPubkey;
        lease.totalDepositRequired = _totalDepositRequired;
        lease.currentDeposit = 0;
        lease.leaseStartTime = 0; // Set when activated
        lease.leaseEndTime = 0; // Set when activated
        lease.fundingDeadline = block.timestamp + FUNDING_TIMEOUT;
        lease.state = LeaseState.Pending_Funding;
        lease.funderCount = _funderPubkeys.length;
        
        // Initialize funders
        for (uint256 i = 0; i < _funderPubkeys.length; i++) {
            lease.funderAddresses.push(_funderPubkeys[i]);
            lease.funders[_funderPubkeys[i]] = Funder({
                pubkey: _funderPubkeys[i],
                targetAmount: _funderAmounts[i],
                depositedAmount: 0,
                contributionPercentage: _funderAmounts[i].mul(BASIS_POINTS).div(_totalDepositRequired),
                hasDeposited: false,
                hasSigned: false
            });
            
            // Track user leases
            userLeases[_funderPubkeys[i]].push(leaseId);
        }
        
        // Track primary leaseholder
        userLeases[_lesseePubkey].push(leaseId);
        
        emit LeaseInitialized(
            leaseId,
            _lesseePubkey,
            _lessorPubkey,
            _totalDepositRequired,
            lease.fundingDeadline
        );
        
        return leaseId;
    }

    /**
     * @dev Contribute to lease deposit funding
     * @param _leaseId Lease identifier
     */
    function contributeDeposit(uint256 _leaseId) 
        external 
        payable 
        nonReentrant 
        validLease(_leaseId)
        inState(_leaseId, LeaseState.Pending_Funding)
    {
        Lease storage lease = leases[_leaseId];
        
        require(block.timestamp <= lease.fundingDeadline, "Funding period expired");
        require(lease.funders[msg.sender].pubkey != address(0), "Not a registered funder");
        require(!lease.funders[msg.sender].hasDeposited, "Already deposited");
        
        uint256 targetAmount = lease.funders[msg.sender].targetAmount;
        require(msg.value == targetAmount, "Incorrect contribution amount");
        
        // Update funder state
        lease.funders[msg.sender].depositedAmount = msg.value;
        lease.funders[msg.sender].hasDeposited = true;
        lease.funders[msg.sender].hasSigned = true; // Contribution implies signature
        
        // Update lease deposit
        lease.currentDeposit = lease.currentDeposit.add(msg.value);
        
        emit FunderContribution(_leaseId, msg.sender, msg.value, lease.currentDeposit);
        
        // Check if all funds are collected
        if (lease.currentDeposit == lease.totalDepositRequired) {
            _activateLease(_leaseId);
        }
    }

    /**
     * @dev Sign the lease agreement (for co-signers who haven't deposited yet)
     * @param _leaseId Lease identifier
     */
    function signLease(uint256 _leaseId) 
        external 
        validLease(_leaseId)
        inState(_leaseId, LeaseState.Pending_Funding)
    {
        Lease storage lease = leases[_leaseId];
        
        require(lease.funders[msg.sender].pubkey != address(0), "Not a registered funder");
        require(!lease.funders[msg.sender].hasSigned, "Already signed");
        
        lease.funders[msg.sender].hasSigned = true;
    }

    /**
     * @dev Activate lease when full deposit is collected
     */
    function _activateLease(uint256 _leaseId) internal {
        Lease storage lease = leases[_leaseId];
        
        lease.state = LeaseState.Active;
        lease.leaseStartTime = block.timestamp;
        lease.leaseEndTime = block.timestamp + 365 days; // Default 1-year lease
        
        // Prepare contribution percentages array for event
        uint256[] memory percentages = new uint256[](lease.funderCount);
        for (uint256 i = 0; i < lease.funderCount; i++) {
            address funderAddr = lease.funderAddresses[i];
            percentages[i] = lease.funders[funderAddr].contributionPercentage;
        }
        
        emit FractionalDepositSecured(
            _leaseId,
            lease.funderCount,
            lease.totalDepositRequired,
            percentages
        );
        
        emit LeaseActivated(_leaseId, block.timestamp);
    }

    /**
     * @dev Handle funding timeout - refund all contributors
     * @param _leaseId Lease identifier
     */
    function handleFundingTimeout(uint256 _leaseId) 
        external 
        nonReentrant 
        validLease(_leaseId)
        inState(_leaseId, LeaseState.Pending_Funding)
    {
        Lease storage lease = leases[_leaseId];
        
        require(block.timestamp > lease.fundingDeadline, "Funding period not expired");
        
        lease.state = LeaseState.Terminated;
        
        // Refund all contributors
        for (uint256 i = 0; i < lease.funderCount; i++) {
            address funderAddr = lease.funderAddresses[i];
            Funder storage funder = lease.funders[funderAddr];
            
            if (funder.hasDeposited && funder.depositedAmount > 0) {
                (bool success, ) = payable(funderAddr).call{value: funder.depositedAmount}("");
                require(success, "Refund transfer failed");
                
                emit RefundProcessed(_leaseId, funderAddr, funder.depositedAmount);
            }
        }
        
        emit LeaseTerminated(_leaseId, block.timestamp);
    }

    /**
     * @dev Terminate lease and return deposits pro-rata
     * @param _leaseId Lease identifier
     */
    function terminateLease(uint256 _leaseId) 
        external 
        nonReentrant 
        validLease(_leaseId)
        onlyLeaseLessor(_leaseId)
        inState(_leaseId, LeaseState.Active)
    {
        Lease storage lease = leases[_leaseId];
        
        lease.state = LeaseState.Terminated;
        
        // Return deposits pro-rata to all funders
        uint256 totalRefunded = 0;
        for (uint256 i = 0; i < lease.funderCount; i++) {
            address funderAddr = lease.funderAddresses[i];
            Funder storage funder = lease.funders[funderAddr];
            
            if (funder.hasDeposited && funder.depositedAmount > 0) {
                uint256 refundAmount = funder.depositedAmount;
                
                (bool success, ) = payable(funderAddr).call{value: refundAmount}("");
                require(success, "Refund transfer failed");
                
                totalRefunded = totalRefunded.add(refundAmount);
                emit RefundProcessed(_leaseId, funderAddr, refundAmount);
            }
        }
        
        // Handle any remaining dust (should be zero in perfect pro-rata)
        uint256 remainingDust = lease.totalDepositRequired.sub(totalRefunded);
        if (remainingDust > 0) {
            // Assign remaining dust to primary leaseholder
            (bool success, ) = payable(lease.lesseePubkey).call{value: remainingDust}("");
            require(success, "Dust transfer failed");
        }
        
        emit LeaseTerminated(_leaseId, block.timestamp);
    }

    /**
     * @dev Get lease information
     */
    function getLeaseInfo(uint256 _leaseId) 
        external 
        view 
        validLease(_leaseId)
        returns (
            address lesseePubkey,
            address lessorPubkey,
            uint256 totalDepositRequired,
            uint256 currentDeposit,
            uint256 leaseStartTime,
            uint256 leaseEndTime,
            uint256 fundingDeadline,
            LeaseState state,
            uint256 funderCount
        ) 
    {
        Lease storage lease = leases[_leaseId];
        return (
            lease.lesseePubkey,
            lease.lessorPubkey,
            lease.totalDepositRequired,
            lease.currentDeposit,
            lease.leaseStartTime,
            lease.leaseEndTime,
            lease.fundingDeadline,
            lease.state,
            lease.funderCount
        );
    }

    /**
     * @dev Get funder information for a lease
     */
    function getFunderInfo(uint256 _leaseId, address _funder) 
        external 
        view 
        validLease(_leaseId)
        returns (
            uint256 targetAmount,
            uint256 depositedAmount,
            uint256 contributionPercentage,
            bool hasDeposited,
            bool hasSigned
        ) 
    {
        Funder storage funder = leases[_leaseId].funders[_funder];
        require(funder.pubkey != address(0), "Funder not found");
        
        return (
            funder.targetAmount,
            funder.depositedAmount,
            funder.contributionPercentage,
            funder.hasDeposited,
            funder.hasSigned
        );
    }

    /**
     * @dev Get all funder addresses for a lease
     */
    function getFunderAddresses(uint256 _leaseId) 
        external 
        view 
        validLease(_leaseId)
        returns (address[] memory) 
    {
        return leases[_leaseId].funderAddresses;
    }

    /**
     * @dev Emergency function to handle stuck funds (security measure)
     */
    function emergencyRefund(uint256 _leaseId, address _funder) 
        external 
        onlyOwner 
        nonReentrant 
        validLease(_leaseId)
    {
        Lease storage lease = leases[_leaseId];
        require(lease.state == LeaseState.Pending_Funding, "Only for pending funding");
        
        Funder storage funder = lease.funders[_funder];
        require(funder.pubkey != address(0), "Funder not found");
        require(funder.hasDeposited, "No deposit found");
        
        uint256 refundAmount = funder.depositedAmount;
        funder.depositedAmount = 0;
        funder.hasDeposited = false;
        lease.currentDeposit = lease.currentDeposit.sub(refundAmount);
        
        (bool success, ) = payable(_funder).call{value: refundAmount}("");
        require(success, "Emergency refund failed");
        
        emit RefundProcessed(_leaseId, _funder, refundAmount);
    }
}

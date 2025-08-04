// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

contract SlotGame {
    // ========== SYMBOLS ==========
    uint8 constant CHERRY = 0;
    uint8 constant LEMON = 1;
    uint8 constant ORANGE = 2;
    uint8 constant GRAPE = 3;
    uint8 constant WATERMELON = 4;
    uint8 constant DIAMOND = 5;
    uint8 constant SEVEN = 6;
    uint8 constant BELL = 7;
    uint8 constant LEAF = 8;
    uint8 constant CROWN = 9;

    // ========== PAYOUT MULTIPLIERS ==========
    uint256 constant TRIPLE_SEVEN = 1000;
    uint256 constant TRIPLE_DIAMOND = 500;
    uint256 constant TRIPLE_CROWN = 200;
    uint256 constant TRIPLE_LEAF = 100;
    uint256 constant TRIPLE_BELL = 50;
    uint256 constant TRIPLE_WATERMELON = 25;
    uint256 constant TRIPLE_GRAPE = 15;
    uint256 constant TRIPLE_ORANGE = 10;
    uint256 constant TRIPLE_LEMON = 5;
    uint256 constant TRIPLE_CHERRY = 3;
    uint256 constant SEVEN_LINE = 2;

    // ========== GAME CONSTANTS ==========
    uint256 public constant MIN_BET = 100_000 wei;
    uint256 public constant MAX_BET = 10 ether;
    uint256 public constant REWARD_EXPIRY_TIME = 86400 * 1 seconds; // 24 hours

    // ========== STRUCTS ==========

    struct ActiveSpin {
        address player;
        uint256 betAmount;
        uint256 timestamp;
        uint8 reel1;
        uint8 reel2;
        uint8 reel3;
        bool isProcessed;
    }

    struct PendingReward {
        uint256 amount;
        uint256 spinId;
        uint256 timestamp;
        uint8 reel1;
        uint8 reel2;
        uint8 reel3;
        uint256 multiplier;
        bool isJackpot;
    }

    // ========== STORAGE ==========

    address public owner;
    bool public isActive;
    uint256 public totalSpins;
    uint256 public totalWagered;
    uint256 public totalPayouts;
    uint256 public jackpotHits;
    uint256 public nextSpinId = 1;

    mapping(uint256 => ActiveSpin) public activeSpins; // spinId => ActiveSpin
    mapping(address => PendingReward[]) public pendingRewards; // player => rewards

    // ========== EVENTS ==========
    event SpinStarted(address indexed player, uint256 spinId, uint256 betAmount, uint256 timestamp);
    event SpinResult(address indexed player, uint256 spinId, uint8 reel1, uint8 reel2, uint8 reel3, uint256 timestamp);
    event PayoutCalculated(address indexed player, uint256 spinId, uint256 betAmount, uint8 reel1, uint8 reel2, uint8 reel3, uint256 payout, uint256 multiplier, bool isJackpot, string winType, uint256 timestamp);
    event RewardClaimed(address indexed player, uint256 spinId, uint256 amount, uint256 timestamp);
    event CasinoFunded(uint256 amount, uint256 newBalance);

    // ========== MODIFIERS ==========
    modifier onlyOwner() {
        require(msg.sender == owner, "Not owner");
        _;
    }

    modifier onlyActive() {
        require(isActive, "Game is not active");
        _;
    }

    constructor() {
        owner = msg.sender;
        isActive = true;
    }

    // ========== FUND CASINO ==========
    receive() external payable {
        emit CasinoFunded(msg.value, address(this).balance);
    }

    function fundCasino() external payable {
        emit CasinoFunded(msg.value, address(this).balance);
    }

    // ========== MAIN GAME LOGIC ==========

    function startSpin() public payable onlyActive {
        uint256 betAmount = msg.value;
        require(betAmount >= MIN_BET && betAmount <= MAX_BET, "Invalid bet amount");

        // Pseudo-randomness: Insecure, use Chainlink VRF for production!
        (uint8 r1, uint8 r2, uint8 r3) = _generateSpinResult();

        uint256 spinId = nextSpinId++;
        activeSpins[spinId] = ActiveSpin({
            player: msg.sender,
            betAmount: betAmount,
            timestamp: block.timestamp * 1000,
            reel1: r1,
            reel2: r2,
            reel3: r3,
            isProcessed: false
        });

        totalSpins += 1;
        totalWagered += betAmount;

        emit SpinStarted(msg.sender, spinId, betAmount, block.timestamp * 1000);
        emit SpinResult(msg.sender, spinId, r1, r2, r3, block.timestamp * 1000);
    }

    function processSpinResult(uint256 spinId) public onlyActive {
        ActiveSpin storage spin = activeSpins[spinId];
        require(spin.player == msg.sender, "Not spin owner");
        require(!spin.isProcessed, "Spin already processed");

        (uint256 payout, uint256 multiplier, bool isJackpot, string memory winType) = calculateDetailedPayout(
            spin.reel1, spin.reel2, spin.reel3, spin.betAmount
        );

        spin.isProcessed = true;

        if (payout > 0) {
            pendingRewards[msg.sender].push(PendingReward({
                amount: payout,
                spinId: spinId,
                timestamp: block.timestamp * 1000,
                reel1: spin.reel1,
                reel2: spin.reel2,
                reel3: spin.reel3,
                multiplier: multiplier,
                isJackpot: isJackpot
            }));
            if (isJackpot) {
                jackpotHits += 1;
            }
        }

        emit PayoutCalculated(
            msg.sender,
            spinId,
            spin.betAmount,
            spin.reel1, spin.reel2, spin.reel3,
            payout, multiplier, isJackpot, winType, block.timestamp * 1000
        );
    }

    function spinAndProcess() external payable onlyActive {
        // Call startSpin as internal, not external, so pass msg.value only once
        uint256 betAmount = msg.value;
        require(betAmount >= MIN_BET && betAmount <= MAX_BET, "Invalid bet amount");

        (uint8 r1, uint8 r2, uint8 r3) = _generateSpinResult();

        uint256 spinId = nextSpinId++;
        activeSpins[spinId] = ActiveSpin({
            player: msg.sender,
            betAmount: betAmount,
            timestamp: block.timestamp * 1000,
            reel1: r1,
            reel2: r2,
            reel3: r3,
            isProcessed: false
        });

        totalSpins += 1;
        totalWagered += betAmount;

        emit SpinStarted(msg.sender, spinId, betAmount, block.timestamp * 1000);
        emit SpinResult(msg.sender, spinId, r1, r2, r3, block.timestamp * 1000);

        // Now process
        ActiveSpin storage spin = activeSpins[spinId];
        (uint256 payout, uint256 multiplier, bool isJackpot, string memory winType) = calculateDetailedPayout(
            spin.reel1, spin.reel2, spin.reel3, spin.betAmount
        );

        spin.isProcessed = true;

        if (payout > 0) {
            pendingRewards[msg.sender].push(PendingReward({
                amount: payout,
                spinId: spinId,
                timestamp: block.timestamp * 1000,
                reel1: spin.reel1,
                reel2: spin.reel2,
                reel3: spin.reel3,
                multiplier: multiplier,
                isJackpot: isJackpot
            }));
            if (isJackpot) {
                jackpotHits += 1;
            }
        }

        emit PayoutCalculated(
            msg.sender,
            spinId,
            spin.betAmount,
            spin.reel1, spin.reel2, spin.reel3,
            payout, multiplier, isJackpot, winType, block.timestamp * 1000
        );
    }

    // ========== REWARD CLAIMING ==========

    function claimReward(uint256 spinId) external {
        PendingReward[] storage rewards = pendingRewards[msg.sender];
        uint256 idx = 0;
        bool found = false;
        uint256 amount = 0;

        for (; idx < rewards.length; idx++) {
            if (rewards[idx].spinId == spinId) {
                require(block.timestamp * 1000 <= rewards[idx].timestamp + REWARD_EXPIRY_TIME * 1000, "Reward expired");
                amount = rewards[idx].amount;
                found = true;
                break;
            }
        }
        require(found, "No reward to claim");
        require(address(this).balance >= amount, "Insufficient contract balance");

        // Remove reward
        rewards[idx] = rewards[rewards.length - 1];
        rewards.pop();

        payable(msg.sender).transfer(amount);
        totalPayouts += amount;

        emit RewardClaimed(msg.sender, spinId, amount, block.timestamp * 1000);
    }

    function claimAllRewards() external {
        PendingReward[] storage rewards = pendingRewards[msg.sender];
        uint256 totalAmount = 0;
        uint256 currentTime = block.timestamp * 1000;

        for (uint256 i = 0; i < rewards.length; i++) {
            if (currentTime <= rewards[i].timestamp + REWARD_EXPIRY_TIME * 1000) {
                totalAmount += rewards[i].amount;
                emit RewardClaimed(msg.sender, rewards[i].spinId, rewards[i].amount, currentTime);
            }
        }
        require(totalAmount > 0, "No rewards to claim");
        require(address(this).balance >= totalAmount, "Insufficient contract balance");
        delete pendingRewards[msg.sender];
        totalPayouts += totalAmount;
        payable(msg.sender).transfer(totalAmount);
    }

    // ========== ADMIN ==========
    function withdrawCasinoFunds(uint256 amount) external onlyOwner {
        require(address(this).balance >= amount, "Insufficient contract balance");
        payable(owner).transfer(amount);
    }

    function toggleCasinoStatus() external onlyOwner {
        isActive = !isActive;
    }

    function transferCasinoOwnership(address newOwner) external onlyOwner {
        owner = newOwner;
    }

    function emergencyShutdown() external onlyOwner {
        isActive = false;
    }

    // ========== VIEW ==========

    function getPendingRewards(address player) external view returns (PendingReward[] memory) {
        return pendingRewards[player];
    }

    function getTotalPendingAmount(address player) external view returns (uint256 total) {
        PendingReward[] memory rewards = pendingRewards[player];
        for (uint256 i = 0; i < rewards.length; i++) {
            total += rewards[i].amount;
        }
    }

    function getCasinoStats() external view returns (
        uint256 balance,
        uint256 spins,
        uint256 wagered,
        uint256 payouts,
        uint256 jackpots,
        bool active
    ) {
        return (address(this).balance, totalSpins, totalWagered, totalPayouts, jackpotHits, isActive);
    }

    function getBetLimits() external pure returns (uint256, uint256) {
        return (MIN_BET, MAX_BET);
    }

    function getPayoutTable() external pure returns (uint256[] memory) {
        uint256[] memory arr = new uint256[](10);
        arr[0] = TRIPLE_SEVEN;
        arr[1] = TRIPLE_DIAMOND;
        arr[2] = TRIPLE_CROWN;
        arr[3] = TRIPLE_LEAF;
        arr[4] = TRIPLE_BELL;
        arr[5] = TRIPLE_WATERMELON;
        arr[6] = TRIPLE_GRAPE;
        arr[7] = TRIPLE_ORANGE;
        arr[8] = TRIPLE_LEMON;
        arr[9] = TRIPLE_CHERRY;
        return arr;
    }

    function getSymbolName(uint8 symbol) public pure returns (string memory) {
        if (symbol == CHERRY) return "CHERRY";
        else if (symbol == LEMON) return "LEMON";
        else if (symbol == ORANGE) return "ORANGE";
        else if (symbol == GRAPE) return "GRAPE";
        else if (symbol == WATERMELON) return "WATERMELON";
        else if (symbol == DIAMOND) return "DIAMOND";
        else if (symbol == SEVEN) return "SEVEN";
        else if (symbol == BELL) return "BELL";
        else if (symbol == LEAF) return "LEAF";
        else if (symbol == CROWN) return "CROWN";
        else return "UNKNOWN";
    }

    // ========== INTERNAL RANDOMNESS & PAYOUT ==========
    function _generateSpinResult() internal view returns (uint8, uint8, uint8) {
        return (
            _generateSymbol(keccak256(abi.encodePacked(blockhash(block.number-1), msg.sender, "r1"))),
            _generateSymbol(keccak256(abi.encodePacked(blockhash(block.number-1), msg.sender, "r2"))),
            _generateSymbol(keccak256(abi.encodePacked(blockhash(block.number-1), msg.sender, "r3")))
        );
    }

    function _generateSymbol(bytes32 seed) internal pure returns (uint8) {
        uint16 roll = uint16(uint256(seed) % 1000);
        if (roll < 5) return SEVEN;            // 0.5%
        else if (roll < 15) return DIAMOND;    // 1.0%
        else if (roll < 35) return CROWN;      // 2.0%
        else if (roll < 65) return LEAF;       // 3.0%
        else if (roll < 115) return BELL;      // 5.0%
        else if (roll < 195) return WATERMELON;// 8.0%
        else if (roll < 305) return GRAPE;     // 11.0%
        else if (roll < 455) return ORANGE;    // 15.0%
        else if (roll < 655) return LEMON;     // 20.0%
        else return CHERRY;                    // 34.5%
    }

    // ========== PAYOUT CALCULATION ==========
    function isTripleMatch(uint8 r1, uint8 r2, uint8 r3) public pure returns (bool) {
        return r1 == r2 && r2 == r3;
    }

    function containsSymbol(uint8 r1, uint8 r2, uint8 r3, uint8 target) public pure returns (bool) {
        return r1 == target || r2 == target || r3 == target;
    }

    function getTripleMultiplier(uint8 symbol) public pure returns (uint256) {
        if (symbol == SEVEN) return TRIPLE_SEVEN;
        else if (symbol == DIAMOND) return TRIPLE_DIAMOND;
        else if (symbol == CROWN) return TRIPLE_CROWN;
        else if (symbol == LEAF) return TRIPLE_LEAF;
        else if (symbol == BELL) return TRIPLE_BELL;
        else if (symbol == WATERMELON) return TRIPLE_WATERMELON;
        else if (symbol == GRAPE) return TRIPLE_GRAPE;
        else if (symbol == ORANGE) return TRIPLE_ORANGE;
        else if (symbol == LEMON) return TRIPLE_LEMON;
        else if (symbol == CHERRY) return TRIPLE_CHERRY;
        else return 0;
    }

    function getSpecialMultiplier(uint8 r1, uint8 r2, uint8 r3) public pure returns (uint256) {
        if (containsSymbol(r1, r2, r3, CHERRY)) return SEVEN_LINE;
        else return 0;
    }

    function isJackpotWin(uint8 r1, uint8 r2, uint8 r3) public pure returns (bool) {
        return r1 == SEVEN && r2 == SEVEN && r3 == SEVEN;
    }

    function calculatePayout(uint8 r1, uint8 r2, uint8 r3, uint256 bet) public pure returns (uint256 payout, uint256 multiplier, bool jackpot) {
        if (isTripleMatch(r1, r2, r3)) {
            multiplier = getTripleMultiplier(r1);
        } else {
            multiplier = getSpecialMultiplier(r1, r2, r3);
        }
        payout = bet * multiplier;
        jackpot = isJackpotWin(r1, r2, r3);
    }

    function calculateDetailedPayout(uint8 r1, uint8 r2, uint8 r3, uint256 bet) public pure returns (uint256 payout, uint256 multiplier, bool jackpot, string memory winType) {
        (payout, multiplier, jackpot) = calculatePayout(r1, r2, r3, bet);
        if (jackpot) winType = "MEGA JACKPOT!";
        else if (isTripleMatch(r1, r2, r3)) winType = "TRIPLE MATCH";
        else if (multiplier > 0) winType = "SPECIAL WIN";
        else winType = "NO WIN";
    }
}

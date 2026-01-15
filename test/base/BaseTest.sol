// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {ERC1155Holder} from "@openzeppelin/contracts/token/ERC1155/utils/ERC1155Holder.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC1155} from "@openzeppelin/contracts/token/ERC1155/IERC1155.sol";

import {MockUSDC} from "../mocks/MockUSDC.sol";
import {IConditionalTokens} from "../../src/interfaces/IConditionalTokens.sol";

/// @title BaseTest - Base test contract supporting multiple test modes
/// @notice Supports three modes via MODE env var:
///   MODE=0 (default): Local Anvil with deployed CTF
///   MODE=1: Mainnet fork with new custom condition
///   MODE=2: Mainnet fork with existing Polymarket condition
abstract contract BaseTest is Test, ERC1155Holder {
    // Test modes
    uint256 constant MODE_ANVIL = 0;
    uint256 constant MODE_MAINNET_CUSTOM = 1;
    uint256 constant MODE_MAINNET_EXISTING = 2;

    // Polygon Mainnet addresses
    address constant POLYGON_CTF = 0x4D97DCd97eC945f40cF65F87097ACe5EA0476045;
    address constant POLYGON_USDC = 0x2791Bca1f2de4661ED88A30C99A7a9449Aa84174;

    // Existing Polymarket condition (provided by user)
    bytes32 constant EXISTING_CONDITION_ID = 0x2603d5576c488e4f2a4fa41677917044e796917b2ff251d639b635062fe6b068;
    uint256 constant EXISTING_YES_TOKEN_ID = 103177127930055330392441373349372732434896433945295434937281341249293735506094;
    uint256 constant EXISTING_NO_TOKEN_ID = 5607394821438033480329831490709557904290234461314111313418562435616991179510;

    IConditionalTokens public ctf;
    IERC20 public usdc;
    MockUSDC public mockUsdc; // Only used in MODE_ANVIL and MODE_MAINNET_CUSTOM

    bytes32 public conditionId;
    uint256 public yesTokenId;
    uint256 public noTokenId;
    uint256[] public partition;

    address public oracle = address(0x1);
    bytes32 public questionId = keccak256("test-question");

    // Test users - using fixed addresses and ensuring they're clean EOAs
    address public alice;
    address public bob;

    // Current test mode
    uint256 public testMode;

    // CTF address (for anvil mode)
    address public ctfAddress;

    function setUp() public virtual {
        // Get test mode from environment (default: 0 = anvil)
        testMode = vm.envOr("MODE", uint256(0));

        // Initialize test users as clean EOAs
        // Using makeAddr and then ensuring no code exists at those addresses
        alice = makeAddr("alice");
        bob = makeAddr("bob");

        // Clear any code at these addresses (important for mainnet forks)
        vm.etch(alice, "");
        vm.etch(bob, "");

        if (testMode == MODE_ANVIL) {
            _setupAnvilMode();
        } else if (testMode == MODE_MAINNET_CUSTOM) {
            _setupMainnetCustomMode();
        } else if (testMode == MODE_MAINNET_EXISTING) {
            _setupMainnetExistingMode();
        } else {
            revert("Invalid MODE. Use 0 (anvil), 1 (mainnet_custom), or 2 (mainnet_existing)");
        }

        // Setup partition for binary condition
        partition = new uint256[](2);
        partition[0] = 1; // YES (0b01)
        partition[1] = 2; // NO (0b10)
    }

    /// @notice MODE=0: Local Anvil with deployed CTF
    function _setupAnvilMode() internal {
        // Get CTF address from environment (must be deployed first)
        ctfAddress = vm.envOr("CTF_ADDRESS", address(0));
        require(ctfAddress != address(0), "CTF_ADDRESS env var must be set for MODE=0. Deploy CTF first.");

        ctf = IConditionalTokens(ctfAddress);

        // Deploy mock USDC
        mockUsdc = new MockUSDC();
        usdc = IERC20(address(mockUsdc));

        // Prepare new condition
        ctf.prepareCondition(oracle, questionId, 2);
        conditionId = ctf.getConditionId(oracle, questionId, 2);

        // Calculate token IDs
        bytes32 yesCollectionId = ctf.getCollectionId(bytes32(0), conditionId, 1);
        bytes32 noCollectionId = ctf.getCollectionId(bytes32(0), conditionId, 2);
        yesTokenId = ctf.getPositionId(usdc, yesCollectionId);
        noTokenId = ctf.getPositionId(usdc, noCollectionId);
    }

    /// @notice MODE=1: Mainnet fork with new custom condition
    function _setupMainnetCustomMode() internal {
        // Use mainnet CTF
        ctf = IConditionalTokens(POLYGON_CTF);

        // Deploy mock USDC (we mint our own for testing)
        mockUsdc = new MockUSDC();
        usdc = IERC20(address(mockUsdc));

        // Prepare new condition on forked CTF
        ctf.prepareCondition(oracle, questionId, 2);
        conditionId = ctf.getConditionId(oracle, questionId, 2);

        // Calculate token IDs with our mock USDC
        bytes32 yesCollectionId = ctf.getCollectionId(bytes32(0), conditionId, 1);
        bytes32 noCollectionId = ctf.getCollectionId(bytes32(0), conditionId, 2);
        yesTokenId = ctf.getPositionId(usdc, yesCollectionId);
        noTokenId = ctf.getPositionId(usdc, noCollectionId);
    }

    /// @notice MODE=2: Mainnet fork with existing Polymarket condition
    function _setupMainnetExistingMode() internal {
        // Use mainnet CTF and USDC
        ctf = IConditionalTokens(POLYGON_CTF);
        usdc = IERC20(POLYGON_USDC);

        // Use existing condition and token IDs
        conditionId = EXISTING_CONDITION_ID;
        yesTokenId = EXISTING_YES_TOKEN_ID;
        noTokenId = EXISTING_NO_TOKEN_ID;

        // Verify condition exists
        uint256 outcomeSlotCount = ctf.getOutcomeSlotCount(conditionId);
        require(outcomeSlotCount == 2, "Existing condition should have 2 outcomes");
    }

    /// @notice Mint USDC and split into position tokens for a recipient
    /// @dev Works for MODE=0 and MODE=1. For MODE=2, use _dealPositionTokens
    function _mintPositionTokens(address to, uint256 amount) internal {
        require(testMode != MODE_MAINNET_EXISTING, "Use _dealPositionTokens for MODE=2");

        // Mint USDC to this contract
        mockUsdc.mint(address(this), amount);
        usdc.approve(address(ctf), amount);

        // Split into position tokens
        ctf.splitPosition(usdc, bytes32(0), conditionId, partition, amount);

        // Transfer to recipient
        IERC1155(address(ctf)).safeTransferFrom(address(this), to, yesTokenId, amount, "");
        IERC1155(address(ctf)).safeTransferFrom(address(this), to, noTokenId, amount, "");
    }

    /// @notice Mint only YES tokens for a recipient
    function _mintYesTokens(address to, uint256 amount) internal {
        require(testMode != MODE_MAINNET_EXISTING, "Use _dealPositionTokens for MODE=2");

        mockUsdc.mint(address(this), amount);
        usdc.approve(address(ctf), amount);
        ctf.splitPosition(usdc, bytes32(0), conditionId, partition, amount);
        IERC1155(address(ctf)).safeTransferFrom(address(this), to, yesTokenId, amount, "");
    }

    /// @notice Mint only NO tokens for a recipient
    function _mintNoTokens(address to, uint256 amount) internal {
        require(testMode != MODE_MAINNET_EXISTING, "Use _dealPositionTokens for MODE=2");

        mockUsdc.mint(address(this), amount);
        usdc.approve(address(ctf), amount);
        ctf.splitPosition(usdc, bytes32(0), conditionId, partition, amount);
        IERC1155(address(ctf)).safeTransferFrom(address(this), to, noTokenId, amount, "");
    }

    /// @notice Deal position tokens to an address (for MODE=2 with existing positions)
    /// @dev Uses vm.deal equivalent for ERC1155 - finds a holder and transfers from them
    function _dealPositionTokens(address to, uint256 amount) internal {
        // For existing positions, we need to find someone who holds them
        // or use deal to set balance directly
        // Using vm.store to directly set ERC1155 balance

        // ERC1155 balances are stored at: keccak256(tokenId, keccak256(account, slot))
        // For the CTF contract, we'll use deal with USDC then split

        // Deal USDC to this contract
        deal(address(usdc), address(this), amount);
        usdc.approve(address(ctf), amount);

        // Split into position tokens
        ctf.splitPosition(usdc, bytes32(0), conditionId, partition, amount);

        // Transfer to recipient
        IERC1155(address(ctf)).safeTransferFrom(address(this), to, yesTokenId, amount, "");
        IERC1155(address(ctf)).safeTransferFrom(address(this), to, noTokenId, amount, "");
    }

    /// @notice Deal only YES tokens (for MODE=2)
    function _dealYesTokens(address to, uint256 amount) internal {
        deal(address(usdc), address(this), amount);
        usdc.approve(address(ctf), amount);
        ctf.splitPosition(usdc, bytes32(0), conditionId, partition, amount);
        IERC1155(address(ctf)).safeTransferFrom(address(this), to, yesTokenId, amount, "");
    }

    /// @notice Deal only NO tokens (for MODE=2)
    function _dealNoTokens(address to, uint256 amount) internal {
        deal(address(usdc), address(this), amount);
        usdc.approve(address(ctf), amount);
        ctf.splitPosition(usdc, bytes32(0), conditionId, partition, amount);
        IERC1155(address(ctf)).safeTransferFrom(address(this), to, noTokenId, amount, "");
    }

    /// @notice Get position tokens - uses appropriate method based on mode
    function _getPositionTokens(address to, uint256 amount) internal {
        if (testMode == MODE_MAINNET_EXISTING) {
            _dealPositionTokens(to, amount);
        } else {
            _mintPositionTokens(to, amount);
        }
    }

    /// @notice Get YES tokens - uses appropriate method based on mode
    function _getYesTokens(address to, uint256 amount) internal {
        if (testMode == MODE_MAINNET_EXISTING) {
            _dealYesTokens(to, amount);
        } else {
            _mintYesTokens(to, amount);
        }
    }

    /// @notice Get NO tokens - uses appropriate method based on mode
    function _getNoTokens(address to, uint256 amount) internal {
        if (testMode == MODE_MAINNET_EXISTING) {
            _dealNoTokens(to, amount);
        } else {
            _mintNoTokens(to, amount);
        }
    }

    /// @notice Get YES token balance for an address
    function _yesBalance(address account) internal view returns (uint256) {
        return IERC1155(address(ctf)).balanceOf(account, yesTokenId);
    }

    /// @notice Get NO token balance for an address
    function _noBalance(address account) internal view returns (uint256) {
        return IERC1155(address(ctf)).balanceOf(account, noTokenId);
    }

    /// @notice Get USDC balance - handles both mock and real USDC
    function _usdcBalance(address account) internal view returns (uint256) {
        return usdc.balanceOf(account);
    }

    /// @notice Skip test if not in expected mode
    modifier onlyMode(uint256 expectedMode) {
        if (testMode != expectedMode) {
            return;
        }
        _;
    }

    /// @notice Skip test if in specific mode
    modifier skipMode(uint256 modeToSkip) {
        if (testMode == modeToSkip) {
            return;
        }
        _;
    }
}

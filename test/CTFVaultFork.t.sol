// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {console} from "forge-std/console.sol";
import {ERC1155Holder} from "@openzeppelin/contracts/token/ERC1155/utils/ERC1155Holder.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC1155} from "@openzeppelin/contracts/token/ERC1155/IERC1155.sol";

import {CTFVault} from "../src/CTFVault.sol";
import {IConditionalTokens} from "../src/interfaces/IConditionalTokens.sol";

/// @title CTFVaultForkTest - Fork test against Polygon mainnet CTF
/// @notice Tests the vault against the real Polymarket CTF contract
contract CTFVaultForkTest is Test, ERC1155Holder {
    // Polygon Mainnet addresses
    address constant CTF_ADDRESS = 0x4D97DCd97eC945f40cF65F87097ACe5EA0476045;
    address constant USDC_ADDRESS = 0x2791Bca1f2de4661ED88A30C99A7a9449Aa84174;

    IConditionalTokens public ctf;
    IERC20 public usdc;
    CTFVault public vault;

    bytes32 public conditionId;
    uint256 public yesTokenId;
    uint256 public noTokenId;
    uint256[] public partition;

    address public oracle;
    bytes32 public questionId;

    address public alice = makeAddr("alice");
    address public bob = makeAddr("bob");

    function setUp() public {
        // Fork Polygon mainnet
        // Note: Set POLYGON_RPC_URL env var or use default
        string memory rpcUrl = vm.envOr("POLYGON_RPC_URL", string("https://polygon-rpc.com"));
        vm.createSelectFork(rpcUrl);

        // Clear any bytecode at test addresses (they may have code on mainnet)
        vm.etch(alice, "");
        vm.etch(bob, "");

        ctf = IConditionalTokens(CTF_ADDRESS);
        usdc = IERC20(USDC_ADDRESS);

        // Setup our own condition for testing
        oracle = address(this);
        questionId = keccak256(abi.encodePacked("test-fork-question", block.timestamp));

        // Prepare condition (2 outcomes: YES/NO)
        ctf.prepareCondition(oracle, questionId, 2);

        // Calculate conditionId
        conditionId = ctf.getConditionId(oracle, questionId, 2);
        console.log("ConditionId:");
        console.logBytes32(conditionId);

        // Calculate token IDs
        bytes32 yesCollectionId = ctf.getCollectionId(bytes32(0), conditionId, 1);
        bytes32 noCollectionId = ctf.getCollectionId(bytes32(0), conditionId, 2);
        yesTokenId = ctf.getPositionId(usdc, yesCollectionId);
        noTokenId = ctf.getPositionId(usdc, noCollectionId);

        console.log("YES Token ID:", yesTokenId);
        console.log("NO Token ID:", noTokenId);

        // Setup partition
        partition = new uint256[](2);
        partition[0] = 1; // YES
        partition[1] = 2; // NO

        // Deploy vault
        vault = new CTFVault(
            CTF_ADDRESS,
            USDC_ADDRESS,
            conditionId,
            yesTokenId,
            noTokenId
        );

        console.log("Vault deployed at:", address(vault));
    }

    /*//////////////////////////////////////////////////////////////
                            HELPER FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    function _dealUsdc(address to, uint256 amount) internal {
        deal(USDC_ADDRESS, to, amount);
    }

    function _mintPositionTokens(address to, uint256 amount) internal {
        _dealUsdc(address(this), amount);
        usdc.approve(CTF_ADDRESS, amount);
        ctf.splitPosition(usdc, bytes32(0), conditionId, partition, amount);
        IERC1155(CTF_ADDRESS).safeTransferFrom(address(this), to, yesTokenId, amount, "");
        IERC1155(CTF_ADDRESS).safeTransferFrom(address(this), to, noTokenId, amount, "");
    }

    function _yesBalance(address account) internal view returns (uint256) {
        return IERC1155(CTF_ADDRESS).balanceOf(account, yesTokenId);
    }

    function _noBalance(address account) internal view returns (uint256) {
        return IERC1155(CTF_ADDRESS).balanceOf(account, noTokenId);
    }

    /*//////////////////////////////////////////////////////////////
                            CTF DIRECT TESTS
    //////////////////////////////////////////////////////////////*/

    function test_Fork_CTFSplitPosition() public {
        uint256 amount = 1000e6; // 1000 USDC

        _dealUsdc(address(this), amount);
        assertEq(usdc.balanceOf(address(this)), amount, "Should have USDC");

        usdc.approve(CTF_ADDRESS, amount);
        ctf.splitPosition(usdc, bytes32(0), conditionId, partition, amount);

        assertEq(_yesBalance(address(this)), amount, "Should have YES tokens");
        assertEq(_noBalance(address(this)), amount, "Should have NO tokens");
        assertEq(usdc.balanceOf(address(this)), 0, "USDC should be spent");

        console.log("Split successful: %s USDC -> %s YES + %s NO", amount, amount, amount);
    }

    function test_Fork_CTFMergePositions() public {
        uint256 amount = 1000e6;

        // First split
        _dealUsdc(address(this), amount);
        usdc.approve(CTF_ADDRESS, amount);
        ctf.splitPosition(usdc, bytes32(0), conditionId, partition, amount);

        // Then merge
        ctf.mergePositions(usdc, bytes32(0), conditionId, partition, amount);

        assertEq(_yesBalance(address(this)), 0, "YES should be burned");
        assertEq(_noBalance(address(this)), 0, "NO should be burned");
        assertEq(usdc.balanceOf(address(this)), amount, "USDC should be returned");

        console.log("Merge successful: %s YES + %s NO -> %s USDC", amount, amount, amount);
    }

    /*//////////////////////////////////////////////////////////////
                            VAULT DEPOSIT TESTS
    //////////////////////////////////////////////////////////////*/

    function test_Fork_VaultDeposit() public {
        uint256 amount = 1000e6;

        _mintPositionTokens(alice, amount);

        vm.startPrank(alice);
        IERC1155(CTF_ADDRESS).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, amount);
        vault.deposit(noTokenId, amount);
        vm.stopPrank();

        assertEq(vault.balanceOf(alice), amount * 2, "Alice should have shares");
        assertEq(vault.totalYesInVault(), amount, "Vault should track YES");
        assertEq(vault.totalNoInVault(), amount, "Vault should track NO");

        console.log("Deposit successful: Alice deposited %s YES + %s NO", amount, amount);
    }

    /*//////////////////////////////////////////////////////////////
                            VAULT MERGE TESTS
    //////////////////////////////////////////////////////////////*/

    function test_Fork_VaultMerge() public {
        uint256 amount = 1000e6;

        // Setup: deposit tokens
        _mintPositionTokens(alice, amount);
        vm.startPrank(alice);
        IERC1155(CTF_ADDRESS).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, amount);
        vault.deposit(noTokenId, amount);
        vm.stopPrank();

        // Merge
        uint256 mergedAmount = vault.merge();

        assertEq(mergedAmount, amount, "Should merge full amount");
        assertEq(vault.totalYesInVault(), 0, "YES should be 0");
        assertEq(vault.totalNoInVault(), 0, "NO should be 0");
        assertEq(vault.totalUsdcInVault(), amount, "USDC should be tracked");
        assertEq(usdc.balanceOf(address(vault)), amount, "Vault should hold USDC");

        console.log("Vault merge successful: %s complete sets -> %s USDC", amount, amount);
    }

    /*//////////////////////////////////////////////////////////////
                            VAULT SPLIT TESTS
    //////////////////////////////////////////////////////////////*/

    function test_Fork_VaultSplit() public {
        uint256 amount = 1000e6;

        // Setup: deposit and merge to get USDC
        _mintPositionTokens(alice, amount);
        vm.startPrank(alice);
        IERC1155(CTF_ADDRESS).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, amount);
        vault.deposit(noTokenId, amount);
        vm.stopPrank();

        vault.merge();
        assertEq(vault.totalUsdcInVault(), amount);

        // Split
        vault.split(amount);

        assertEq(vault.totalUsdcInVault(), 0, "USDC should be 0");
        assertEq(vault.totalYesInVault(), amount, "YES should be restored");
        assertEq(vault.totalNoInVault(), amount, "NO should be restored");

        console.log("Vault split successful: %s USDC -> %s YES + %s NO", amount, amount, amount);
    }

    /*//////////////////////////////////////////////////////////////
                        FULL INTEGRATION TEST
    //////////////////////////////////////////////////////////////*/

    function test_Fork_FullCycle() public {
        uint256 amount = 1000e6;

        console.log("=== FULL CYCLE TEST ===");

        // 1. Deposit Phase
        console.log("1. Deposit Phase");
        _mintPositionTokens(alice, amount);
        vm.startPrank(alice);
        IERC1155(CTF_ADDRESS).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, amount);
        vault.deposit(noTokenId, amount);
        vm.stopPrank();
        console.log("   Alice deposited %s YES + %s NO, got %s shares", amount, amount, vault.balanceOf(alice));

        // 2. Merge Phase
        console.log("2. Merge Phase");
        vault.merge();
        console.log("   Merged: YES=%s, NO=%s, USDC=%s", vault.totalYesInVault(), vault.totalNoInVault(), vault.totalUsdcInVault());

        // 3. Split Phase
        console.log("3. Split Phase");
        vault.split(amount);
        console.log("   Split: YES=%s, NO=%s, USDC=%s", vault.totalYesInVault(), vault.totalNoInVault(), vault.totalUsdcInVault());

        // 4. Withdraw Phase
        console.log("4. Withdraw Phase");
        vm.startPrank(alice);
        vault.withdraw(amount, yesTokenId);
        vault.withdraw(amount, noTokenId);
        vm.stopPrank();
        console.log("   Alice withdrew: YES=%s, NO=%s", _yesBalance(alice), _noBalance(alice));

        // Verify final state
        assertEq(_yesBalance(alice), amount, "Alice should have YES back");
        assertEq(_noBalance(alice), amount, "Alice should have NO back");
        assertEq(vault.balanceOf(alice), 0, "Alice should have no shares");
        assertEq(vault.totalYesInVault(), 0);
        assertEq(vault.totalNoInVault(), 0);
        assertEq(vault.totalUsdcInVault(), 0);

        console.log("=== FULL CYCLE COMPLETE ===");
    }
}

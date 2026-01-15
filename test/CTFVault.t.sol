// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {BaseTest} from "./base/BaseTest.sol";
import {CTFVault} from "../src/CTFVault.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC1155} from "@openzeppelin/contracts/token/ERC1155/IERC1155.sol";

/// @title CTFVaultTest - Test CTFVault deposit, withdraw, merge, split operations
contract CTFVaultTest is BaseTest {
    CTFVault public vault;

    function setUp() public override {
        super.setUp();

        // Deploy vault
        vault = new CTFVault(
            address(ctf),
            address(usdc),
            conditionId,
            yesTokenId,
            noTokenId
        );
    }

    /*//////////////////////////////////////////////////////////////
                            DEPOSIT TESTS
    //////////////////////////////////////////////////////////////*/

    function test_DepositYes() public {
        uint256 amount = 1000e6;

        // Mint YES tokens to alice
        _getYesTokens(alice, amount);

        // Alice approves vault
        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);

        // Alice deposits YES tokens
        vault.deposit(yesTokenId, amount);
        vm.stopPrank();

        // Verify balances
        assertEq(_yesBalance(alice), 0, "Alice should have no YES tokens");
        assertEq(_yesBalance(address(vault)), amount, "Vault should have YES tokens");
        assertEq(vault.balanceOf(alice), amount, "Alice should have shares");
        assertEq(vault.userYesDeposits(alice), amount, "Alice YES deposits tracked");
        assertEq(vault.totalYesInVault(), amount, "Total YES in vault tracked");
    }

    function test_DepositNo() public {
        uint256 amount = 500e6;

        // Mint NO tokens to bob
        _getNoTokens(bob, amount);

        // Bob approves vault
        vm.startPrank(bob);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);

        // Bob deposits NO tokens
        vault.deposit(noTokenId, amount);
        vm.stopPrank();

        // Verify balances
        assertEq(_noBalance(bob), 0, "Bob should have no NO tokens");
        assertEq(_noBalance(address(vault)), amount, "Vault should have NO tokens");
        assertEq(vault.balanceOf(bob), amount, "Bob should have shares");
        assertEq(vault.userNoDeposits(bob), amount, "Bob NO deposits tracked");
        assertEq(vault.totalNoInVault(), amount, "Total NO in vault tracked");
    }

    function test_DepositMultipleUsers() public {
        uint256 aliceAmount = 1000e6;
        uint256 bobAmount = 500e6;

        // Mint tokens
        _getYesTokens(alice, aliceAmount);
        _getNoTokens(bob, bobAmount);

        // Alice deposits YES
        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, aliceAmount);
        vm.stopPrank();

        // Bob deposits NO
        vm.startPrank(bob);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(noTokenId, bobAmount);
        vm.stopPrank();

        // Verify
        assertEq(vault.balanceOf(alice), aliceAmount);
        assertEq(vault.balanceOf(bob), bobAmount);
        assertEq(vault.totalSupply(), aliceAmount + bobAmount);
        assertEq(vault.totalYesInVault(), aliceAmount);
        assertEq(vault.totalNoInVault(), bobAmount);
    }

    function test_RevertDepositInvalidToken() public {
        uint256 invalidTokenId = 12345;

        vm.expectRevert("Invalid token");
        vault.deposit(invalidTokenId, 100e6);
    }

    function test_RevertDepositZeroAmount() public {
        vm.expectRevert("Amount must be > 0");
        vault.deposit(yesTokenId, 0);
    }

    function test_RevertDepositExceedsYesLimit() public {
        uint256 maxDeposit = vault.MAX_DEPOSIT_PER_USER();
        uint256 overLimit = maxDeposit + 1;

        // Mint enough tokens
        _getYesTokens(alice, overLimit);

        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);

        vm.expectRevert("Exceeds YES limit");
        vault.deposit(yesTokenId, overLimit);
        vm.stopPrank();
    }

    function test_RevertDepositExceedsNoLimit() public {
        uint256 maxDeposit = vault.MAX_DEPOSIT_PER_USER();
        uint256 overLimit = maxDeposit + 1;

        // Mint enough tokens
        _getNoTokens(bob, overLimit);

        vm.startPrank(bob);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);

        vm.expectRevert("Exceeds NO limit");
        vault.deposit(noTokenId, overLimit);
        vm.stopPrank();
    }

    function test_DepositUpToLimit() public {
        uint256 maxDeposit = vault.MAX_DEPOSIT_PER_USER();

        // Mint max tokens
        _getYesTokens(alice, maxDeposit);

        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);

        // Should succeed at exactly the limit
        vault.deposit(yesTokenId, maxDeposit);
        vm.stopPrank();

        assertEq(vault.userYesDeposits(alice), maxDeposit);
    }

    /*//////////////////////////////////////////////////////////////
                            WITHDRAW TESTS
    //////////////////////////////////////////////////////////////*/

    function test_WithdrawYes() public {
        uint256 amount = 1000e6;

        // Setup: Alice deposits YES
        _getYesTokens(alice, amount);
        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, amount);

        // Withdraw
        vault.withdraw(amount, yesTokenId);
        vm.stopPrank();

        // Verify
        assertEq(_yesBalance(alice), amount, "Alice should have YES tokens back");
        assertEq(vault.balanceOf(alice), 0, "Alice should have no shares");
        assertEq(vault.userYesDeposits(alice), 0, "Alice YES deposits should be 0");
        assertEq(vault.totalYesInVault(), 0, "Total YES should be 0");
    }

    function test_WithdrawNo() public {
        uint256 amount = 500e6;

        // Setup: Bob deposits NO
        _getNoTokens(bob, amount);
        vm.startPrank(bob);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(noTokenId, amount);

        // Withdraw
        vault.withdraw(amount, noTokenId);
        vm.stopPrank();

        // Verify
        assertEq(_noBalance(bob), amount, "Bob should have NO tokens back");
        assertEq(vault.balanceOf(bob), 0, "Bob should have no shares");
        assertEq(vault.userNoDeposits(bob), 0, "Bob NO deposits should be 0");
        assertEq(vault.totalNoInVault(), 0, "Total NO should be 0");
    }

    function test_WithdrawPartial() public {
        uint256 depositAmount = 1000e6;
        uint256 withdrawAmount = 400e6;

        // Setup
        _getYesTokens(alice, depositAmount);
        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, depositAmount);

        // Partial withdraw
        vault.withdraw(withdrawAmount, yesTokenId);
        vm.stopPrank();

        // Verify
        assertEq(_yesBalance(alice), withdrawAmount);
        assertEq(vault.balanceOf(alice), depositAmount - withdrawAmount);
        assertEq(vault.userYesDeposits(alice), depositAmount - withdrawAmount);
    }

    function test_RevertWithdrawInvalidToken() public {
        uint256 invalidTokenId = 12345;

        // Setup: deposit first
        _getYesTokens(alice, 100e6);
        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, 100e6);

        vm.expectRevert("Invalid token");
        vault.withdraw(100e6, invalidTokenId);
        vm.stopPrank();
    }

    function test_RevertWithdrawZeroAmount() public {
        vm.expectRevert("Shares must be > 0");
        vault.withdraw(0, yesTokenId);
    }

    function test_RevertWithdrawInsufficientShares() public {
        // Alice has no shares
        vm.startPrank(alice);
        vm.expectRevert("Insufficient shares");
        vault.withdraw(100e6, yesTokenId);
        vm.stopPrank();
    }

    function test_RevertWithdrawWrongTokenType() public {
        uint256 amount = 1000e6;

        // Alice deposits YES tokens
        _getYesTokens(alice, amount);
        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, amount);

        // Try to withdraw NO tokens (which Alice didn't deposit)
        vm.expectRevert("Exceeds NO deposit");
        vault.withdraw(amount, noTokenId);
        vm.stopPrank();
    }

    function test_RevertWithdrawExceedsDeposit() public {
        uint256 yesAmount = 500e6;
        uint256 noAmount = 500e6;

        // Alice deposits both YES and NO to have more total shares than YES deposit
        _getPositionTokens(alice, yesAmount);
        _getNoTokens(alice, noAmount); // Additional NO tokens

        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, yesAmount);  // 500 YES deposited
        vault.deposit(noTokenId, noAmount * 2); // 1000 NO deposited (500 + 500)
        vm.stopPrank();

        // Alice has 1500 total shares but only 500 YES deposit
        assertEq(vault.balanceOf(alice), yesAmount + noAmount * 2);
        assertEq(vault.userYesDeposits(alice), yesAmount);

        // Try to withdraw more YES than deposited (has enough shares, but not enough YES deposit)
        vm.startPrank(alice);
        vm.expectRevert("Exceeds YES deposit");
        vault.withdraw(yesAmount + 1, yesTokenId);
        vm.stopPrank();
    }

    /*//////////////////////////////////////////////////////////////
                        DEPOSIT-WITHDRAW INTEGRATION
    //////////////////////////////////////////////////////////////*/

    function test_DepositWithdrawCycle() public {
        uint256 amount = 1000e6;

        // Mint tokens to alice
        _getPositionTokens(alice, amount);

        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);

        // Deposit YES and NO
        vault.deposit(yesTokenId, amount);
        vault.deposit(noTokenId, amount);

        assertEq(vault.balanceOf(alice), amount * 2);
        assertEq(vault.totalYesInVault(), amount);
        assertEq(vault.totalNoInVault(), amount);

        // Withdraw YES and NO
        vault.withdraw(amount, yesTokenId);
        vault.withdraw(amount, noTokenId);

        vm.stopPrank();

        // Verify all back to original
        assertEq(_yesBalance(alice), amount);
        assertEq(_noBalance(alice), amount);
        assertEq(vault.balanceOf(alice), 0);
        assertEq(vault.totalYesInVault(), 0);
        assertEq(vault.totalNoInVault(), 0);
    }

    /*//////////////////////////////////////////////////////////////
                            MERGE TESTS
    //////////////////////////////////////////////////////////////*/

    function test_Merge() public {
        uint256 amount = 1000e6;

        // Setup: deposit both YES and NO tokens
        _getPositionTokens(alice, amount);
        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, amount);
        vault.deposit(noTokenId, amount);
        vm.stopPrank();

        // Verify pre-merge state
        assertEq(vault.totalYesInVault(), amount);
        assertEq(vault.totalNoInVault(), amount);
        assertEq(vault.totalUsdcInVault(), 0);

        // Merge
        uint256 mergedAmount = vault.merge();

        // Verify post-merge state
        assertEq(mergedAmount, amount, "Should merge full amount");
        assertEq(vault.totalYesInVault(), 0, "YES should be 0 after merge");
        assertEq(vault.totalNoInVault(), 0, "NO should be 0 after merge");
        assertEq(vault.totalUsdcInVault(), amount, "USDC should equal merged amount");
        assertEq(usdc.balanceOf(address(vault)), amount, "Vault should hold USDC");
    }

    function test_MergePartial() public {
        uint256 yesAmount = 1000e6;
        uint256 noAmount = 600e6;

        // Setup: deposit unequal amounts
        _getYesTokens(alice, yesAmount);
        _getNoTokens(bob, noAmount);

        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, yesAmount);
        vm.stopPrank();

        vm.startPrank(bob);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(noTokenId, noAmount);
        vm.stopPrank();

        // Merge (should merge min(yes, no) = 600)
        uint256 mergedAmount = vault.merge();

        // Verify
        assertEq(mergedAmount, noAmount, "Should merge NO amount (smaller)");
        assertEq(vault.totalYesInVault(), yesAmount - noAmount, "Remaining YES");
        assertEq(vault.totalNoInVault(), 0, "NO should be 0");
        assertEq(vault.totalUsdcInVault(), noAmount, "USDC should equal merged");
    }

    function test_RevertMergeNoCompleteSets() public {
        uint256 amount = 1000e6;

        // Only deposit YES tokens
        _getYesTokens(alice, amount);
        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, amount);
        vm.stopPrank();

        // Try to merge with no NO tokens
        vm.expectRevert("No complete sets");
        vault.merge();
    }

    /*//////////////////////////////////////////////////////////////
                            SPLIT TESTS
    //////////////////////////////////////////////////////////////*/

    function test_Split() public {
        uint256 depositAmount = 1000e6;

        // Setup: deposit tokens and merge to get USDC
        _getPositionTokens(alice, depositAmount);
        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, depositAmount);
        vault.deposit(noTokenId, depositAmount);
        vm.stopPrank();

        vault.merge();

        // Verify USDC in vault
        assertEq(vault.totalUsdcInVault(), depositAmount);
        assertEq(vault.totalYesInVault(), 0);
        assertEq(vault.totalNoInVault(), 0);

        // Split
        uint256 splitAmount = 500e6;
        vault.split(splitAmount);

        // Verify post-split state
        assertEq(vault.totalUsdcInVault(), depositAmount - splitAmount, "USDC reduced");
        assertEq(vault.totalYesInVault(), splitAmount, "YES tokens created");
        assertEq(vault.totalNoInVault(), splitAmount, "NO tokens created");
    }

    function test_SplitAll() public {
        uint256 amount = 1000e6;

        // Setup: deposit and merge
        _getPositionTokens(alice, amount);
        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, amount);
        vault.deposit(noTokenId, amount);
        vm.stopPrank();

        vault.merge();

        // Split all USDC
        vault.split(amount);

        // Verify
        assertEq(vault.totalUsdcInVault(), 0);
        assertEq(vault.totalYesInVault(), amount);
        assertEq(vault.totalNoInVault(), amount);
    }

    function test_RevertSplitZeroAmount() public {
        vm.expectRevert("Amount must be > 0");
        vault.split(0);
    }

    function test_RevertSplitInsufficientUsdc() public {
        // No USDC in vault
        vm.expectRevert("Insufficient USDC");
        vault.split(100e6);
    }

    /*//////////////////////////////////////////////////////////////
                    FULL INTEGRATION TEST
    //////////////////////////////////////////////////////////////*/

    function test_FullCycle_DepositMergeSplitWithdraw() public {
        uint256 amount = 1000e6;

        // 1. Deposit Phase
        _getPositionTokens(alice, amount);
        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, amount);
        vault.deposit(noTokenId, amount);
        vm.stopPrank();

        assertEq(vault.balanceOf(alice), amount * 2, "Alice should have 2x shares");

        // 2. Merge Phase
        vault.merge();
        assertEq(vault.totalUsdcInVault(), amount);
        assertEq(usdc.balanceOf(address(vault)), amount);

        // 3. Split Phase
        vault.split(amount);
        assertEq(vault.totalUsdcInVault(), 0);
        assertEq(vault.totalYesInVault(), amount);
        assertEq(vault.totalNoInVault(), amount);

        // 4. Withdraw Phase
        vm.startPrank(alice);
        vault.withdraw(amount, yesTokenId);
        vault.withdraw(amount, noTokenId);
        vm.stopPrank();

        // Verify final state
        assertEq(_yesBalance(alice), amount, "Alice got YES back");
        assertEq(_noBalance(alice), amount, "Alice got NO back");
        assertEq(vault.balanceOf(alice), 0, "Alice has no shares");
        assertEq(vault.totalYesInVault(), 0);
        assertEq(vault.totalNoInVault(), 0);
        assertEq(vault.totalUsdcInVault(), 0);
    }

    /*//////////////////////////////////////////////////////////////
                        VIEW FUNCTION TESTS
    //////////////////////////////////////////////////////////////*/

    function test_GetVaultBalances() public {
        uint256 yesAmount = 1000e6;
        uint256 noAmount = 500e6;

        _getYesTokens(alice, yesAmount);
        _getNoTokens(bob, noAmount);

        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, yesAmount);
        vm.stopPrank();

        vm.startPrank(bob);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(noTokenId, noAmount);
        vm.stopPrank();

        (uint256 yes, uint256 no, uint256 usdcBal) = vault.getVaultBalances();
        assertEq(yes, yesAmount);
        assertEq(no, noAmount);
        assertEq(usdcBal, 0);
    }

    function test_GetCompleteSets() public {
        uint256 yesAmount = 1000e6;
        uint256 noAmount = 600e6;

        _getYesTokens(alice, yesAmount);
        _getNoTokens(bob, noAmount);

        vm.startPrank(alice);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(yesTokenId, yesAmount);
        vm.stopPrank();

        vm.startPrank(bob);
        IERC1155(address(ctf)).setApprovalForAll(address(vault), true);
        vault.deposit(noTokenId, noAmount);
        vm.stopPrank();

        uint256 completeSets = vault.getCompleteSets();
        assertEq(completeSets, noAmount, "Complete sets should be min(yes, no)");
    }
}

// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {BaseTest} from "./base/BaseTest.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC1155} from "@openzeppelin/contracts/token/ERC1155/IERC1155.sol";

/// @title CTFIntegration - Test CTF split/merge operations
/// @notice These tests verify that the ConditionalTokens contract works as expected
/// @dev Supports all three test modes via BaseTest
contract CTFIntegrationTest is BaseTest {
    function setUp() public override {
        super.setUp();
    }

    /*//////////////////////////////////////////////////////////////
                            CONDITION TESTS
    //////////////////////////////////////////////////////////////*/

    function test_ConditionPrepared() public view {
        // Verify condition was prepared correctly
        uint256 outcomeSlotCount = ctf.getOutcomeSlotCount(conditionId);
        assertEq(outcomeSlotCount, 2, "Should have 2 outcome slots");
    }

    function test_TokenIdsCalculated() public view {
        // Verify token IDs are non-zero and different
        assertTrue(yesTokenId != 0, "YES token ID should be non-zero");
        assertTrue(noTokenId != 0, "NO token ID should be non-zero");
        assertTrue(yesTokenId != noTokenId, "YES and NO token IDs should be different");
    }

    /*//////////////////////////////////////////////////////////////
                            SPLIT TESTS
    //////////////////////////////////////////////////////////////*/

    /// @notice Test split using mode-agnostic approach
    function test_SplitPosition() public {
        uint256 amount = 1000e6;

        // Get USDC based on mode
        if (testMode == MODE_MAINNET_EXISTING) {
            deal(address(usdc), address(this), amount);
        } else {
            mockUsdc.mint(address(this), amount);
        }

        usdc.approve(address(ctf), amount);

        // Initial balances
        assertEq(_yesBalance(address(this)), 0);
        assertEq(_noBalance(address(this)), 0);

        // Split position
        ctf.splitPosition(usdc, bytes32(0), conditionId, partition, amount);

        // Verify balances after split
        assertEq(_yesBalance(address(this)), amount, "Should have YES tokens");
        assertEq(_noBalance(address(this)), amount, "Should have NO tokens");
    }

    function test_SplitPosition_MultipleAmounts() public {
        uint256 amount1 = 500e6;
        uint256 amount2 = 300e6;

        // First split
        if (testMode == MODE_MAINNET_EXISTING) {
            deal(address(usdc), address(this), amount1);
        } else {
            mockUsdc.mint(address(this), amount1);
        }
        usdc.approve(address(ctf), amount1);
        ctf.splitPosition(usdc, bytes32(0), conditionId, partition, amount1);

        assertEq(_yesBalance(address(this)), amount1);
        assertEq(_noBalance(address(this)), amount1);

        // Second split
        if (testMode == MODE_MAINNET_EXISTING) {
            deal(address(usdc), address(this), amount2);
        } else {
            mockUsdc.mint(address(this), amount2);
        }
        usdc.approve(address(ctf), amount2);
        ctf.splitPosition(usdc, bytes32(0), conditionId, partition, amount2);

        assertEq(_yesBalance(address(this)), amount1 + amount2);
        assertEq(_noBalance(address(this)), amount1 + amount2);
    }

    /*//////////////////////////////////////////////////////////////
                            MERGE TESTS
    //////////////////////////////////////////////////////////////*/

    function test_MergePositions() public {
        uint256 amount = 1000e6;

        // Get USDC and split to get position tokens
        if (testMode == MODE_MAINNET_EXISTING) {
            deal(address(usdc), address(this), amount);
        } else {
            mockUsdc.mint(address(this), amount);
        }
        usdc.approve(address(ctf), amount);
        ctf.splitPosition(usdc, bytes32(0), conditionId, partition, amount);

        // Verify we have tokens
        assertEq(_yesBalance(address(this)), amount);
        assertEq(_noBalance(address(this)), amount);

        // Merge positions back
        ctf.mergePositions(usdc, bytes32(0), conditionId, partition, amount);

        // Verify balances after merge
        assertEq(_yesBalance(address(this)), 0, "YES tokens should be burned");
        assertEq(_noBalance(address(this)), 0, "NO tokens should be burned");
        assertEq(usdc.balanceOf(address(this)), amount, "USDC should be returned");
    }

    function test_MergePositions_Partial() public {
        uint256 splitAmount = 1000e6;
        uint256 mergeAmount = 400e6;

        // Split
        if (testMode == MODE_MAINNET_EXISTING) {
            deal(address(usdc), address(this), splitAmount);
        } else {
            mockUsdc.mint(address(this), splitAmount);
        }
        usdc.approve(address(ctf), splitAmount);
        ctf.splitPosition(usdc, bytes32(0), conditionId, partition, splitAmount);

        // Partial merge
        ctf.mergePositions(usdc, bytes32(0), conditionId, partition, mergeAmount);

        // Verify partial balances
        assertEq(_yesBalance(address(this)), splitAmount - mergeAmount);
        assertEq(_noBalance(address(this)), splitAmount - mergeAmount);
        assertEq(usdc.balanceOf(address(this)), mergeAmount);
    }

    /*//////////////////////////////////////////////////////////////
                        TRANSFER TESTS
    //////////////////////////////////////////////////////////////*/

    function test_TransferPositionTokens() public {
        uint256 amount = 1000e6;

        // Create position tokens using mode-agnostic helper
        _getPositionTokens(address(this), amount);

        // Transfer YES tokens to alice
        IERC1155(address(ctf)).safeTransferFrom(address(this), alice, yesTokenId, amount, "");

        // Transfer NO tokens to bob
        IERC1155(address(ctf)).safeTransferFrom(address(this), bob, noTokenId, amount, "");

        // Verify balances
        assertEq(_yesBalance(alice), amount);
        assertEq(_noBalance(alice), 0);
        assertEq(_yesBalance(bob), 0);
        assertEq(_noBalance(bob), amount);
    }

    /*//////////////////////////////////////////////////////////////
                    HELPER FUNCTION TESTS
    //////////////////////////////////////////////////////////////*/

    function test_GetPositionTokensHelper() public {
        uint256 amount = 500e6;

        // Use helper to get tokens to alice
        _getPositionTokens(alice, amount);

        assertEq(_yesBalance(alice), amount);
        assertEq(_noBalance(alice), amount);
    }

    function test_GetYesTokensHelper() public {
        uint256 amount = 500e6;

        // Get only YES tokens to alice
        _getYesTokens(alice, amount);

        assertEq(_yesBalance(alice), amount);
        assertEq(_noBalance(alice), 0);
        // NO tokens remain in test contract
        assertEq(_noBalance(address(this)), amount);
    }

    function test_GetNoTokensHelper() public {
        uint256 amount = 500e6;

        // Get only NO tokens to bob
        _getNoTokens(bob, amount);

        assertEq(_yesBalance(bob), 0);
        assertEq(_noBalance(bob), amount);
        // YES tokens remain in test contract
        assertEq(_yesBalance(address(this)), amount);
    }

    /*//////////////////////////////////////////////////////////////
                    MODE-SPECIFIC TESTS
    //////////////////////////////////////////////////////////////*/

    /// @notice Test that existing condition has correct token IDs (MODE=2 only)
    function test_ExistingConditionTokenIds() public onlyMode(MODE_MAINNET_EXISTING) {
        // Verify the hardcoded token IDs match what CTF calculates
        bytes32 yesCollectionId = ctf.getCollectionId(bytes32(0), conditionId, 1);
        bytes32 noCollectionId = ctf.getCollectionId(bytes32(0), conditionId, 2);

        uint256 calculatedYesTokenId = ctf.getPositionId(usdc, yesCollectionId);
        uint256 calculatedNoTokenId = ctf.getPositionId(usdc, noCollectionId);

        assertEq(calculatedYesTokenId, EXISTING_YES_TOKEN_ID, "YES token ID mismatch");
        assertEq(calculatedNoTokenId, EXISTING_NO_TOKEN_ID, "NO token ID mismatch");
    }
}

// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {CTFVault} from "../src/CTFVault.sol";

/// @title DeployCTFVault - Deployment script for CTFVault
/// @notice Deploy with required constructor arguments for a specific Polymarket market
contract DeployCTFVault is Script {
    // Polygon Mainnet addresses
    address constant POLYGON_CTF = 0x4D97DCd97eC945f40cF65F87097ACe5EA0476045;
    address constant POLYGON_USDC = 0x2791Bca1f2de4661ED88A30C99A7a9449Aa84174;

    function run() external {
        // Get deployment parameters from environment
        address ctfAddress = vm.envOr("CTF_ADDRESS", POLYGON_CTF);
        address usdcAddress = vm.envOr("USDC_ADDRESS", POLYGON_USDC);
        bytes32 conditionId = vm.envBytes32("CONDITION_ID");
        uint256 yesTokenId = vm.envUint("YES_TOKEN_ID");
        uint256 noTokenId = vm.envUint("NO_TOKEN_ID");

        console.log("Deploying CTFVault with:");
        console.log("  CTF:", ctfAddress);
        console.log("  USDC:", usdcAddress);
        console.log("  ConditionId:", vm.toString(conditionId));
        console.log("  YES Token ID:", yesTokenId);
        console.log("  NO Token ID:", noTokenId);

        vm.startBroadcast();

        CTFVault vault = new CTFVault(
            ctfAddress,
            usdcAddress,
            conditionId,
            yesTokenId,
            noTokenId
        );

        vm.stopBroadcast();

        console.log("CTFVault deployed at:", address(vault));
    }

    /// @notice Helper to deploy to local anvil with test parameters
    function runLocal() external {
        // These values would be set after deploying CTF to anvil
        address ctfAddress = vm.envAddress("CTF_ADDRESS");
        address usdcAddress = vm.envOr("USDC_ADDRESS", address(0));
        bytes32 conditionId = vm.envBytes32("CONDITION_ID");
        uint256 yesTokenId = vm.envUint("YES_TOKEN_ID");
        uint256 noTokenId = vm.envUint("NO_TOKEN_ID");

        console.log("Deploying CTFVault to local anvil...");

        vm.startBroadcast();

        CTFVault vault = new CTFVault(
            ctfAddress,
            usdcAddress,
            conditionId,
            yesTokenId,
            noTokenId
        );

        vm.stopBroadcast();

        console.log("CTFVault deployed at:", address(vault));
    }
}

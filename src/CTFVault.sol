// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC1155} from "@openzeppelin/contracts/token/ERC1155/IERC1155.sol";
import {ERC1155Holder} from "@openzeppelin/contracts/token/ERC1155/utils/ERC1155Holder.sol";
import {IConditionalTokens} from "./interfaces/IConditionalTokens.sol";

contract CTFVault is ERC20, ERC1155Holder {
    // Immutable configuration
    IConditionalTokens public immutable ctf;
    IERC20 public immutable usdc;
    bytes32 public immutable conditionId;
    uint256 public immutable yesTokenId;
    uint256 public immutable noTokenId;

    // Deposit limit: 10,000,000 per user per token type (6 decimals)
    uint256 public constant MAX_DEPOSIT_PER_USER = 10_000_000e6;

    // Per-user accounting
    mapping(address => uint256) public userYesDeposits;
    mapping(address => uint256) public userNoDeposits;

    // Internal vault accounting (DO NOT use balanceOf - always use internal state)
    uint256 public totalYesInVault;
    uint256 public totalNoInVault;
    uint256 public totalUsdcInVault;

    // Partition for binary condition: [1, 2] = [YES, NO]
    uint256[] internal _partition;

    // Events
    event Deposit(address indexed user, uint256 indexed tokenId, uint256 amount);
    event Withdraw(address indexed user, uint256 indexed tokenId, uint256 amount);
    event Merge(uint256 amount);
    event Split(uint256 amount);

    constructor(
        address _ctf,
        address _usdc,
        bytes32 _conditionId,
        uint256 _yesTokenId,
        uint256 _noTokenId
    ) ERC20("CTF Vault Share", "CTFV") {
        ctf = IConditionalTokens(_ctf);
        usdc = IERC20(_usdc);
        conditionId = _conditionId;
        yesTokenId = _yesTokenId;
        noTokenId = _noTokenId;

        // Setup partition for binary condition
        _partition = new uint256[](2);
        _partition[0] = 1; // YES (0b01)
        _partition[1] = 2; // NO (0b10)
    }

    function deposit(uint256 tokenId, uint256 amount) external {
        require(tokenId == yesTokenId || tokenId == noTokenId, "Invalid token");
        require(amount > 0, "Amount must be > 0");

        // Enforce per-user per-token limit & update accounting
        if (tokenId == yesTokenId) {
            require(
                userYesDeposits[msg.sender] + amount <= MAX_DEPOSIT_PER_USER,
                "Exceeds YES limit"
            );
            userYesDeposits[msg.sender] += amount;
            totalYesInVault += amount;
        } else {
            require(
                userNoDeposits[msg.sender] + amount <= MAX_DEPOSIT_PER_USER,
                "Exceeds NO limit"
            );
            userNoDeposits[msg.sender] += amount;
            totalNoInVault += amount;
        }

        // Transfer ERC1155 from user to vault
        IERC1155(address(ctf)).safeTransferFrom(
            msg.sender,
            address(this),
            tokenId,
            amount,
            ""
        );

        // Mint 1:1 shares
        _mint(msg.sender, amount);

        emit Deposit(msg.sender, tokenId, amount);
    }

    function withdraw(uint256 shares, uint256 tokenId) external {
        require(tokenId == yesTokenId || tokenId == noTokenId, "Invalid token");
        require(shares > 0, "Shares must be > 0");
        require(balanceOf(msg.sender) >= shares, "Insufficient shares");

        // Check user deposited this token type & update accounting
        if (tokenId == yesTokenId) {
            require(userYesDeposits[msg.sender] >= shares, "Exceeds YES deposit");
            require(totalYesInVault >= shares, "Insufficient YES in vault");
            userYesDeposits[msg.sender] -= shares;
            totalYesInVault -= shares;
        } else {
            require(userNoDeposits[msg.sender] >= shares, "Exceeds NO deposit");
            require(totalNoInVault >= shares, "Insufficient NO in vault");
            userNoDeposits[msg.sender] -= shares;
            totalNoInVault -= shares;
        }

        // Burn shares first (CEI pattern)
        _burn(msg.sender, shares);

        // Transfer ERC1155 to user
        IERC1155(address(ctf)).safeTransferFrom(
            address(this),
            msg.sender,
            tokenId,
            shares,
            ""
        );

        emit Withdraw(msg.sender, tokenId, shares);
    }

    function merge() external returns (uint256 amount) {
        // Use internal accounting, NOT balanceOf
        amount = totalYesInVault < totalNoInVault ? totalYesInVault : totalNoInVault;
        require(amount > 0, "No complete sets");

        // Update internal accounting
        totalYesInVault -= amount;
        totalNoInVault -= amount;
        totalUsdcInVault += amount;

        // Call CTF merge - burns YES and NO tokens, receives USDC
        ctf.mergePositions(usdc, bytes32(0), conditionId, _partition, amount);

        emit Merge(amount);
    }

    function split(uint256 amount) external {
        require(amount > 0, "Amount must be > 0");
        // Use internal accounting, NOT balanceOf
        require(totalUsdcInVault >= amount, "Insufficient USDC");

        // Approve CTF to take USDC
        usdc.approve(address(ctf), amount);

        // Update internal accounting
        totalUsdcInVault -= amount;
        totalYesInVault += amount;
        totalNoInVault += amount;

        // Call CTF split - transfers USDC, mints YES and NO tokens
        ctf.splitPosition(usdc, bytes32(0), conditionId, _partition, amount);

        emit Split(amount);
    }

    // View functions
    function getVaultBalances()
        external
        view
        returns (uint256 yesBalance, uint256 noBalance, uint256 usdcBalance)
    {
        return (totalYesInVault, totalNoInVault, totalUsdcInVault);
    }

    function getCompleteSets() external view returns (uint256) {
        return totalYesInVault < totalNoInVault ? totalYesInVault : totalNoInVault;
    }

    function getPartition() external view returns (uint256[] memory) {
        return _partition;
    }

    // Required override for ERC165 support
    function supportsInterface(bytes4 interfaceId)
        public
        view
        override(ERC1155Holder)
        returns (bool)
    {
        return super.supportsInterface(interfaceId);
    }
}

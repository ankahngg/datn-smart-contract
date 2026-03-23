// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

contract BankNFT is ERC721, Ownable {
    address public bank;

    constructor() ERC721("Bank Loan NFT", "bLOAN") Ownable(msg.sender) {}

    modifier onlyBank() {
        require(msg.sender == bank, "Only bank contract");
        _;
    }

    function setBank(address _bank) external onlyOwner {
        bank = _bank;
    }

    /// @notice Mint NFT representing a loan
    function mint(address to, uint256 tokenId) external onlyBank {
        _mint(to, tokenId);
    }

    /// @notice Burn NFT when loan is fully repaid or liquidated
    function burn(uint256 tokenId) external onlyBank {
        _burn(tokenId);
    }
}

pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "@openzeppelin/contracts/token/ERC721/ERC721.sol";

contract MockNFT is ERC721 {
    uint256 public tokenId;

    constructor() ERC721("MockNFT", "MNFT") {}

    function mint(address to) external {
        _mint(to, tokenId++);
    }

}
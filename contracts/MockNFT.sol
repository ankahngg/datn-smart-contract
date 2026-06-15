pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";

contract MockNFT is ERC721URIStorage {
    uint256 public tokenId;

    constructor() ERC721("MockNFT", "MNFT") {}

    function mint(
        address to,
        string memory uri
    ) external {
        uint256 id = tokenId++;

        _mint(to, id);
        _setTokenURI(id, uri);
    }
}
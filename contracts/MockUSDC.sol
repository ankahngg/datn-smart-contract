// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

// Contract này giả lập chức năng cơ bản của USDC trên mạng thử nghiệm
contract MockUSDC is ERC20 {
    // Tên token là "USD Coin", Ký hiệu là "USDC", sử dụng 6 số thập phân.
    constructor() ERC20("USD Coin", "USDC") {
        // Đúc một lượng lớn token cho chính người triển khai (để thử nghiệm)
        // 1,000,000 USDC * 10^6 decimals
        _mint(msg.sender, 1_000_000 * 10**6); 
    }

    // Hàm cho phép bất kỳ ai đúc thêm token cho ví của mình (chỉ dùng cho testnet)
    function mint(address to, uint256 amount) public {
        _mint(to, amount);
    }
    
    // Đảm bảo số thập phân là 6 (USDC có 6 decimals, không phải 18 như ETH/ERC20 mặc định)
    function decimals() public view virtual override returns (uint8) {
        return 6;
    }
}
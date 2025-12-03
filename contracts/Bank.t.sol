// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "./Bank.sol";

contract BankTest is Test {
    Bank bank;
    address user1;
    address user2;

    function setUp() public {
        bank = new Bank();
        user1 = vm.addr(1);
        user2 = vm.addr(2);

        // cấp ETH ban đầu cho user1 và user2
        vm.deal(user1, 10 ether);
        vm.deal(user2, 10 ether);
    }

    function testDeposit() public {
        vm.prank(user1); // giả lập hành động từ user1
        bank.depositEther{value: 1.1 ether}();
        
        uint bal = bank.balancesETH(user1);
        assertEq(bal, 1 ether, "Deposit not recorded correctly");
    }

    function testBalance() public {

    }

    // function testMultipleDeposits() public {
    //     vm.startPrank(user1);
    //     bank.deposit{value: 1 ether}();
    //     bank.deposit{value: 2 ether}();
    //     vm.stopPrank();

    //     assertEq(bank.balances(user1), 3 ether, "Total balance incorrect");
    // }

    // function testWithdraw() public {
    //     vm.startPrank(user1);
    //     bank.deposit{value: 2 ether}();
    //     bank.withdraw(1 ether);
    //     vm.stopPrank();

    //     assertEq(bank.balances(user1), 1 ether, "Balance not reduced correctly");
    // }

    // function testWithdrawFailsIfNotEnough() public {
    //     vm.prank(user1);
    //     vm.expectRevert(bytes("Not enough balance"));
    //     bank.withdraw(1 ether);
    // }

    // function testGetBalance() public {
    //     vm.prank(user1);
    //     bank.deposit{value: 1 ether}();

    //     vm.prank(user1);
    //     uint bal = bank.getBalance();
    //     assertEq(bal, 1 ether);
    // }

    // function testWithdrawTransfersETH() public {
    //     vm.startPrank(user1);
    //     bank.deposit{value: 1 ether}();
    //     vm.stopPrank();

    //     uint balBefore = user1.balance;

    //     vm.startPrank(user1);
    //     bank.withdraw(1 ether);
    //     vm.stopPrank();

    //     uint balAfter = user1.balance;
    //     assertEq(balAfter, balBefore + 1 ether, "ETH not returned to user");
    // }
}

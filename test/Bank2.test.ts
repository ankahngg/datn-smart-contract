import hre from "hardhat";
import { before, beforeEach, describe, it } from "node:test";
import { mintMockUSDC, parseUSDC } from "./utils.js";
import { expect } from "chai";
import { parseAbiItem, parseEther } from "viem";

const { viem, networkHelpers } = await hre.network.connect({
  network: "hardhatOp",
  chainType: "op",
});

describe("Bank2", () => {
  let mockNFT: any;
  let bank: any;
  let usdc: any;
  let oracle: any;
  let publicClient: any;
  let walletClient: any;



  // Deploy USDC and mint some to test accounts before running tests
  // Before mean this block will run once before all tests in this describe block
  before(async function () {
    publicClient = await viem.getPublicClient();
    walletClient = await viem.getWalletClients();

    // Deploy and Mint some USDC to walletClient
    usdc = await viem.deployContract("MockUSDC");
    console.log("usdc address:", usdc.address);
    await mintMockUSDC(
      usdc,
      walletClient[0].account.address,
      parseUSDC("1000000"), // 1,000,000 USDC
      publicClient,
    );
    await mintMockUSDC(
      usdc,
      walletClient[1].account.address,
      parseUSDC("2000000"), // 2,000,000 USDC
      publicClient,
    );
    await mintMockUSDC(
      usdc,
      walletClient[2].account.address,
      parseUSDC("1000000"), // 1,000,000 USDC
      publicClient,
    );

    // Deploy Mock Oracle
    oracle = await viem.deployContract("MockOracleDeployer");
    console.log("oracle address:", oracle.address);

    // Deploy NFT contract
    mockNFT = await viem.deployContract("MockNFT");
    console.log("mockNFT address:", mockNFT.address);

    // Deploy Bank contract
    bank = await viem.deployContract("Bank2", [oracle.address, usdc.address]);
    console.log("bank address:", bank.address);

    // Mint some NFTs to walletClient[0] for testing
    for (let i = 0; i < 3; i++) {
      const mintNFTTx = await mockNFT.write.mint([walletClient[0].account.address], {
        account: walletClient[0].account,
      });
      await publicClient.waitForTransactionReceipt({ hash: mintNFTTx });
    }
    console.log("Minted 3 NFTs to walletClient[0]");
  });

  
  // Test USDC deployment and minting
  describe("MockUSDC Tests", () => {
    it("Should mint correct amounts to wallet[0]", async () => {
        console.log("Checking balance of wallet[0]...");
      const balance = await usdc.read.balanceOf([
        walletClient[0].account.address,
      ]);
      console.log("Balance of wallet[0]:", balance.toString());
      expect(balance).to.equal(parseUSDC("1000000"));
    });

    it("Should mint correct amounts to wallet[1]", async () => {
      const balance = await usdc.read.balanceOf([
        walletClient[1].account.address,
      ]);
      expect(balance).to.equal(parseUSDC("2000000"));
    });

    it("Should mint correct amounts to wallet[2]", async () => {
      const balance = await usdc.read.balanceOf([
        walletClient[2].account.address,
      ]);
      expect(balance).to.equal(parseUSDC("1000000"));
    });

    it("Should have correct total supply", async () => {
      const totalSupply = await usdc.read.totalSupply();
      expect(totalSupply).to.equal(parseUSDC("4000000"));
    });
  });

  // Test ETH deposits and withdrawals
  describe("ETH Deposits and Withdraw", () => {
    it("Should deposit , withdraw and update ETH balances correctly", async () => {
      // Deposit 1 ETH
      const depositAmount = parseEther("1");
      const depositTx = await bank.write.depositEther({
        account: walletClient[0].account,
        value: depositAmount,
      });
      // Wait for the transaction to be mined
      await publicClient.waitForTransactionReceipt({ hash: depositTx });
      // Check balance after deposit
      let balance = await bank.read.balancesETH([
        walletClient[0].account.address,
      ]);
      expect(balance).to.equal(depositAmount);

      // Deposit another 1 ETH
      const secondDepositAmount = parseEther("1");
      const secondDepositTx = await bank.write.depositEther({
        account: walletClient[0].account,
        value: secondDepositAmount,
      });
      // Wait for the transaction to be mined
      await publicClient.waitForTransactionReceipt({ hash: secondDepositTx });
      // Check balance after second deposit
      balance = await bank.read.balancesETH([walletClient[0].account.address]);
      expect(balance).to.equal(depositAmount + secondDepositAmount);

      // Withdraw 0.5 ETH
      const withdrawAmount = parseEther("0.5");
      const withdrawTx = await bank.write.withdrawEther([withdrawAmount], {
        account: walletClient[0].account,
      });
      // Wait for the transaction to be mined
      await publicClient.waitForTransactionReceipt({ hash: withdrawTx });
      // Check balance after withdrawal
      balance = await bank.read.balancesETH([walletClient[0].account.address]);
      expect(balance).to.equal(
        depositAmount + secondDepositAmount - withdrawAmount,
      );
    });
  });

  // Test USDC deposits and withdrawals
  describe("USDC Deposits and Withdraw", () => {
    it("Should deposit, withdraw and update USDC balances correctly", async () => {
        ////// First Deposit //////
      const depositAmount = parseUSDC("1000"); // 1,000 USDC with 6 decimals
      // Approve USDC transfer
      console.log("Approving USDC transfer...");
      const approveTx = await usdc.write.approve(
        [bank.address, depositAmount],
        {
          account: walletClient[0].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: approveTx });

      // Check allowance
      const allowance = await usdc.read.allowance([
        walletClient[0].account.address,
        bank.address,
      ]);
      console.log("Allowance:", allowance.toString());

      // Deposit USDC
      console.log("Depositing USDC...");
      const depositTx = await bank.write.depositUSDC([depositAmount], {
        account: walletClient[0].account,
      });
      // Wait for the transaction to be mined
      await publicClient.waitForTransactionReceipt({ hash: depositTx });
      // Check balance after deposit
      console.log("Checking USDC balance in Bank...");
      let balance = await bank.read.balancesUSDC([
        walletClient[0].account.address,
      ]);
      expect(balance).to.equal(depositAmount);

      ////// Second Deposit /////
      const secondDepositAmount = parseUSDC("500"); // 500 USDC
      // Approve second deposit
      const secondApproveTx = await usdc.write.approve(
        [bank.address, secondDepositAmount],
        {
          account: walletClient[0].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: secondApproveTx });

      // Deposit second amount
      const secondDepositTx = await bank.write.depositUSDC(
        [secondDepositAmount],
        {
          account: walletClient[0].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: secondDepositTx });
      // Check balance after second deposit
      balance = await bank.read.balancesUSDC([walletClient[0].account.address]);
      expect(balance).to.equal(depositAmount + secondDepositAmount);

      ////// Withdraw //////
      // Withdraw 500 USDC
      const withdrawAmount = parseUSDC("500");
      const withdrawTx = await bank.write.withdrawUSDC([withdrawAmount], {
        account: walletClient[0].account,
      });
      await publicClient.waitForTransactionReceipt({ hash: withdrawTx });
      balance = await bank.read.balancesUSDC([walletClient[0].account.address]);
      expect(balance).to.equal(depositAmount + secondDepositAmount - withdrawAmount);
    });
  });

  // Test NFT collateral deposits and withdrawals
    describe("NFT Collateral Deposits and Withdraw", () => {
        it("Should deposit, withdraw and update NFT collateral correctly", async () => {
            // Approve Bank to transfer NFT
            const approveTx = await mockNFT.write.approve([bank.address, 0], {
                account: walletClient[0].account,
            });
            await publicClient.waitForTransactionReceipt({ hash: approveTx });

            // Deposit NFT with token ID 0
            const tokenId = 0n;
            const depositTx = await bank.write.depositNFT([mockNFT.address, tokenId], {
                account: walletClient[0].account,
            });
            // Wait for the transaction to be mined
            await publicClient.waitForTransactionReceipt({ hash: depositTx });
            // Check event emitted
            const events = await publicClient.getLogs({
                address: bank.address,
                event: parseAbiItem('event DepositNFT(address owner, address indexed nftAddress, uint256 tokenId,uint nftId, uint timestamp)'),

            });

            console.log("DepositNFT Events:", events);
            const depositEvent = events[0];
            console.log("NFT Deposit Event:", depositEvent);
            
            // Check collateral after deposit
            let nftId = depositEvent.args.nftId;
            let collateral = await bank.read.userNFTs([nftId]);
            console.log("Collateral after deposit:", collateral);

            expect(collateral[0].toLowerCase()).to.equal(walletClient[0].account.address); // owner
            expect(collateral[1].toLowerCase()).to.equal(mockNFT.address); // nftAddress
            expect(collateral[2]).to.equal(tokenId); // tokenId
            expect(collateral[3]).to.equal(false); // isLocked should be false after deposit

            // Check that the Bank contract now owns the NFT
            const nftOwner = await mockNFT.read.ownerOf([tokenId]);
            expect(nftOwner.toLowerCase()).to.equal(bank.address);
            
            // Withdraw NFT
            const withdrawTx = await bank.write.withdrawNFT([nftId], {
                account: walletClient[0].account,
            });
            await publicClient.waitForTransactionReceipt({ hash: withdrawTx }); 
            // Check collateral after withdrawal
            collateral = await bank.read.userNFTs([nftId]);
            console.log("Collateral after withdrawal:", collateral);
            expect(collateral[0]).to.equal("0x0000000000000000000000000000000000000000"); // collateral should be default value after withdrawal
            
            // Check that the user owns the NFT again
            const nftOwnerAfterWithdraw = await mockNFT.read.ownerOf([tokenId]);
            expect(nftOwnerAfterWithdraw.toLowerCase()).to.equal(walletClient[0].account.address);
        });
    });
});

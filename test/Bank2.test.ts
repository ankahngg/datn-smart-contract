import hre from "hardhat";
import { before, beforeEach, describe, it } from "node:test";
import { mintMockUSDC, parseUSDC } from "./utils.js";
import { expect } from "chai";
import { parseAbiItem, parseEther } from "viem";

const { viem, networkHelpers } = await hre.network.connect({
  network: "hardhatOp",
  chainType: "op",
});

enum CollateralType {
  ETH,
  NFT,
}

 enum LoanStatus {
        ACTIVE,
        PAID,
        AUCTION,
        LIQUIDATED
    }

describe("Bank2", () => {
  let mockNFT: any;
  let bank: any;
  let usdc: any;
  let oracle: any;
  let publicClient: any;
  let walletClient: any;
  let bankNFT: any;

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

    // Deploy BankNFT contract
    bankNFT = await viem.deployContract("BankNFT");
    console.log("bankNFT address:", bankNFT.address);

    // Deploy Bank contract
    bank = await viem.deployContract("Bank2", [
      oracle.address,
      usdc.address,
      bankNFT.address,
    ]);
    console.log("bank address:", bank.address);

    // Set Bank address in BankNFT contract
    const setBankTx = await bankNFT.write.setBank([bank.address], {
      account: walletClient[0].account,
    });
    await publicClient.waitForTransactionReceipt({ hash: setBankTx });

    // Mint some NFTs to walletClient[0] for testing
    for (let i = 0; i < 3; i++) {
      const mintNFTTx = await mockNFT.write.mint(
        [walletClient[0].account.address],
        {
          account: walletClient[0].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: mintNFTTx });
      console.log(`Minted NFT with token ID ${i} to walletClient[0]`);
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
  // After test Wallet0 ETH amount is 1.5 ETH because we deposited 2 ETH and withdrew 0.5 ETH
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
  // After test Wallet0 USDC amount is 1,000 USDC because we deposited 1,500 USDC and withdrew 500 USDC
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
      expect(balance).to.equal(
        depositAmount + secondDepositAmount - withdrawAmount,
      );
    });
  });

  // Test NFT collateral deposits and withdrawals
  // After test Wallet0 has no NFT collateral because we deposited NFT with token ID 0 and withdrew it
  describe("NFT Collateral Deposits and Withdraw", () => {
    it("Should deposit, withdraw and update NFT collateral correctly", async () => {
      // Approve Bank to transfer NFT
      const approveTx = await mockNFT.write.approve([bank.address, 0], {
        account: walletClient[0].account,
      });
      await publicClient.waitForTransactionReceipt({ hash: approveTx });

      // Deposit NFT with token ID 0
      const tokenId = 0n;
      const depositTx = await bank.write.depositNFT(
        [mockNFT.address, tokenId],
        {
          account: walletClient[0].account,
        },
      );
      // Wait for the transaction to be mined
      await publicClient.waitForTransactionReceipt({ hash: depositTx });
      // Check event emitted
      const events = await publicClient.getLogs({
        address: bank.address,
        event: parseAbiItem(
          "event DepositNFT(address owner, address indexed nftAddress, uint256 tokenId,uint nftId, uint timestamp)",
        ),
      });

      console.log("DepositNFT Events:", events);
      const depositEvent = events[0];
      console.log("NFT Deposit Event:", depositEvent);

      // Check collateral after deposit
      let nftId = depositEvent.args.nftId;
      let collateral = await bank.read.userNFTs([nftId]);
      console.log("Collateral after deposit:", collateral);

      expect(collateral[0].toLowerCase()).to.equal(
        walletClient[0].account.address,
      ); // owner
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
      expect(collateral[0]).to.equal(
        "0x0000000000000000000000000000000000000000",
      ); // collateral should be default value after withdrawal

      // Check that the user owns the NFT again
      const nftOwnerAfterWithdraw = await mockNFT.read.ownerOf([tokenId]);
      expect(nftOwnerAfterWithdraw.toLowerCase()).to.equal(
        walletClient[0].account.address,
      );
    });
  });

  // Test create and cancel Loan Application
  // After tests Wallet0 has no loan applications because we created 2 applications and canceled both of them
  describe("Create And Cancel Loan Application", () => {
    // Test creating a loan application using ETH as collateral
    it("Should create a loan application using eth correctly", async () => {
      // Wallet[0] currently has 1.5 ETH and 1,000 USDC in the Bank contract after previous tests
      // Wallet[0] creates a loan application using 1 ETH as collateral and requesting 500 USDC loan
      const collateralAmount = parseEther("1");
      const loanAmount = parseUSDC("500");
      const interestRate = 5n; // 5% interest rate per month
      const duration = 3n; // 3 months loan duration
      const createLoanTx = await bank.write.createLoanApplication(
        [
          CollateralType.ETH,
          collateralAmount,
          0n,
          loanAmount,
          interestRate,
          duration,
        ], // 0 for ETH collateral
        {
          account: walletClient[0].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: createLoanTx });

      // Check create application event emitted
      const events = await publicClient.getLogs({
        address: bank.address,
        event: parseAbiItem(
          "event CreateLoanApplication(uint indexed applicationId, address indexed borrower, uint8 collateralType,uint collateralAmount,uint nftId, uint timestamp)",
        ),
      });
      const createLoanEvent = events[0];
      console.log("CreateLoanApplication Event:", createLoanEvent);
      expect(createLoanEvent.args.borrower.toLowerCase()).to.equal(
        walletClient[0].account.address,
      );
      expect(createLoanEvent.args.collateralType).to.equal(CollateralType.ETH);
      expect(createLoanEvent.args.collateralAmount).to.equal(collateralAmount);
      expect(createLoanEvent.args.nftId).to.equal(0n); // should be 0 for ETH collateral

      // Check ETH user is subtracted from balance and held in contract as collateral
      const balance = await bank.read.balancesETH([
        walletClient[0].account.address,
      ]);
      expect(balance).to.equal(parseEther("0.5")); // Because 1.5 ETH - 1 ETH collateral = 0.5 ETH remaining balance for the user

      // Check Loan Offer event emitted with correct details
      const loanOfferEvents = await publicClient.getLogs({
        address: bank.address,
        event: parseAbiItem(
          "event CreateLoanOffer(uint indexed offerId, uint indexed applicationId, address indexed lender, uint loanAmount, uint interestRate, uint duration, uint timestamp)",
        ),
      });
      const loanOfferEvent = loanOfferEvents[0];
      console.log("LoanOffer Event:", loanOfferEvent);
      expect(loanOfferEvent.args.applicationId).to.equal(
        createLoanEvent.args.applicationId,
      );
      expect(loanOfferEvent.args.loanAmount).to.equal(loanAmount);
      expect(loanOfferEvent.args.interestRate).to.equal(interestRate);
      expect(loanOfferEvent.args.duration).to.equal(duration);
    });

    // Test creating a loan application using NFT as collateral
    it("Should create a loan application using NFT correctly", async () => {
      // Wallet[0] current NFT collateral is empty after previous tests because we deposited NFT with token ID 0 and withdrew it
      // Wallet[0] creates a loan application using NFT with token ID 1 as collateral and requesting 800 USDC loan

      ///// Deposit NFT collateral first /////
      // Approve Bank to transfer NFT with token ID 1
      const approveTx = await mockNFT.write.approve([bank.address, 1], {
        account: walletClient[0].account,
      });
      await publicClient.waitForTransactionReceipt({ hash: approveTx });
      // Deposit NFT with token ID 1
      const tokenId = 1n;
      const depositTx = await bank.write.depositNFT(
        [mockNFT.address, tokenId],
        {
          account: walletClient[0].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: depositTx });
      // Check deposit event emitted
      const depositEvents = await publicClient.getLogs({
        address: bank.address,
        event: parseAbiItem(
          "event DepositNFT(address owner, address indexed nftAddress, uint256 tokenId,uint nftId, uint timestamp)",
        ),
      });
      console.log("DepositNFT Events:", depositEvents);
      const depositEvent = depositEvents[0];
      console.log("DepositNFT Event:", depositEvent);
      const nftId = depositEvent.args.nftId;

      ///// Create Loan Application /////
      const loanAmount = parseUSDC("800");
      const interestRate = 7n;
      const duration = 6n;
      const createLoanTx = await bank.write.createLoanApplication(
        [
          CollateralType.NFT,
          0n,
          nftId,
          loanAmount,
          interestRate,
          duration,
        ], // 1 for NFT collateral
        {
          account: walletClient[0].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: createLoanTx });
      // Check create application event emitted
      const events = await publicClient.getLogs({
        address: bank.address,
        event: parseAbiItem(
          "event CreateLoanApplication(uint indexed applicationId, address indexed borrower, uint8 collateralType,uint collateralAmount,uint nftId, uint timestamp)",
        ),
      });
      const createLoanEvent = events[0];
      console.log("CreateLoanApplication Event:", createLoanEvent);
      expect(createLoanEvent.args.borrower.toLowerCase()).to.equal(
        walletClient[0].account.address,
      );
      expect(createLoanEvent.args.collateralType).to.equal(
        CollateralType.NFT,
      );
      expect(createLoanEvent.args.collateralAmount).to.equal(0n);
      expect(createLoanEvent.args.nftId).to.equal(nftId); // should be the nftId of the collateral

      // Check Loan Offer event emitted with correct details
      const loanOfferEvents = await publicClient.getLogs({
        address: bank.address,
        event: parseAbiItem(
          "event CreateLoanOffer(uint indexed offerId, uint indexed applicationId, address indexed lender, uint loanAmount, uint interestRate, uint duration, uint timestamp)",
        ),
      });
      const loanOfferEvent = loanOfferEvents[0];
      console.log("LoanOffer Event:", loanOfferEvent);
      expect(loanOfferEvent.args.applicationId).to.equal(
        createLoanEvent.args.applicationId,
      );
      expect(loanOfferEvent.args.loanAmount).to.equal(loanAmount);
      expect(loanOfferEvent.args.interestRate).to.equal(interestRate);
      expect(loanOfferEvent.args.duration).to.equal(duration);

      // Check that the collateral is now locked in the contract
      const collateral = await bank.read.userNFTs([nftId]);
      console.log("Collateral after loan application:", collateral);
      expect(collateral[3]).to.equal(true); // isLocked should be true after creating loan application
    });

    // Test canceling a loan application
    // Test cancel both the application created with ETH collateral and the application created with NFT collateral
    it("Should cancel a loan application correctly", async () => {
      // Wallet[0] currently has 1 ETH collateral locked in the contract from the first loan application test and 1 NFT collateral locked in the contract from the second loan application test

      /////// Wallet[0] cancels the first loan application which used ETH as collateral ///////
      const applicationIdToCancel = 1n; // First application created in previous tests should have ID 1
      const cancelLoanTx = await bank.write.cancelLoanApplication(
        [applicationIdToCancel],
        {
          account: walletClient[0].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: cancelLoanTx });
      // Check cancel application event emitted
      const events = await publicClient.getLogs({
        address: bank.address,
        event: parseAbiItem(
          "event CancelLoanApplication(uint indexed applicationId, address indexed borrower, uint timestamp)",
        ),
      });
      const cancelLoanEvent = events[0];
      console.log("CancelLoanApplication Event:", cancelLoanEvent);
      expect(cancelLoanEvent.args.applicationId).to.equal(applicationIdToCancel);
      expect(cancelLoanEvent.args.borrower.toLowerCase()).to.equal(
        walletClient[0].account.address,
      );

      // Check that the collateral from the canceled application is released back to the user
      const balance = await bank.read.balancesETH([
        walletClient[0].account.address,
      ]);
      expect(balance).to.equal(parseEther("1.5")); // The 1 ETH collateral should be released back, so total balance should be back to 1.5 ETH

      /////// Wallet[0] cancels the second loan application which used NFT as collateral ///////
      const secondApplicationIdToCancel = 2n;
      const secondCancelLoanTx = await bank.write.cancelLoanApplication(
        [secondApplicationIdToCancel],
        {
          account: walletClient[0].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: secondCancelLoanTx });
      // Check second cancel application event emitted
      const secondCancelLoanEvents = await publicClient.getLogs({
        address: bank.address,
        event: parseAbiItem(
          "event CancelLoanApplication(uint indexed applicationId, address indexed borrower, uint timestamp)",
        ),
      });
      const secondCancelLoanEvent = secondCancelLoanEvents[0];
      console.log("Second CancelLoanApplication Event:", secondCancelLoanEvent);
      expect(secondCancelLoanEvent.args.applicationId).to.equal(
        secondApplicationIdToCancel,
      );
      expect(secondCancelLoanEvent.args.borrower.toLowerCase()).to.equal(
        walletClient[0].account.address,
      );
      // Check that the NFT collateral from the canceled application is released back to the user
      const collateral = await bank.read.userNFTs([2n]); // The nftId of the second collateral should be 2 because the first collateral had nftId 1
      console.log("Collateral after canceling second application:", collateral);
      expect(collateral[0].toLowerCase()).to.equal(
        walletClient[0].account.address,
      ); // owner should be the user again after canceling the application
      expect(collateral[1].toLowerCase()).to.equal(mockNFT.address); // nftAddress should be the same
      expect(collateral[2]).to.equal(1n); // tokenId should be the same as the collateral deposited
      expect(collateral[3]).to.equal(false); // isLocked should be false after canceling the application
    });
  });

  // Test create and cancel Loan Offer
  describe("Create And Cancel Loan Offer", () => {
    // This test create a loan Application and 
    // create a loan offer from other, and a loan offer from the borrower himself
    it("Should create a loan offer correctly", async () => {
      // Wallet[1] deposits 2,000 USDC into the Bank contract to have funds available for lending
      const depositAmount = parseUSDC("2000");
      // Approve USDC transfer
      const approveTx = await usdc.write.approve(
        [bank.address, depositAmount],
        {
          account: walletClient[1].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: approveTx });
      // Deposit USDC
      const depositTx = await bank.write.depositUSDC([depositAmount], {
        account: walletClient[1].account,
      });
      await publicClient.waitForTransactionReceipt({ hash: depositTx });

      // Wallet[0] creates a new loan application to have an application available for the offer
      const collateralAmount = parseEther("0.5");
      const loanAmount = parseUSDC("300");
      const interestRate = 6n;
      const duration = 4n;
      const createLoanTx = await bank.write.createLoanApplication(  
      [  CollateralType.ETH,
        collateralAmount,
        0n,
        loanAmount,
        interestRate,
        duration,
      ], // 0 for ETH collateral
        {
          account: walletClient[0].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: createLoanTx });
      // Check create application event emitted
      const applicationEvents = await publicClient.getLogs({
        address: bank.address,
        event: parseAbiItem(
          "event CreateLoanApplication(uint indexed applicationId, address indexed borrower, uint8 collateralType,uint collateralAmount,uint nftId, uint timestamp)",
        ),
      });
      const createLoanEvent = applicationEvents[0];
      console.log("CreateLoanApplication Event:", createLoanEvent);
      const applicationId = createLoanEvent.args.applicationId;

      ///// Wallet[1] creates a loan offer for the application created by Wallet[0] /////
      const offerAmount = parseUSDC("200");
      const offerInterestRate = 7n;
      const offerDuration = 4n;
      const offerLoanTx = await bank.write.createLoanOffer(
        [applicationId, offerAmount, offerInterestRate, offerDuration],
        {
          account: walletClient[1].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: offerLoanTx });
      // Check create offer event emitted
      const offerEvents = await publicClient.getLogs({
        address: bank.address,
        event: parseAbiItem(
          "event CreateLoanOffer(uint indexed offerId, uint indexed applicationId, address indexed lender, uint loanAmount, uint interestRate, uint duration, uint timestamp)",
        ),
      });
      const createLoanOfferEvent = offerEvents[0];
      console.log("CreateLoanOffer Event:", createLoanOfferEvent);
      expect(createLoanOfferEvent.args.applicationId).to.equal(applicationId);
      expect(createLoanOfferEvent.args.lender.toLowerCase()).to.equal(
        walletClient[1].account.address,
      );
      expect(createLoanOfferEvent.args.loanAmount).to.equal(offerAmount);
      expect(createLoanOfferEvent.args.interestRate).to.equal(offerInterestRate);
      expect(createLoanOfferEvent.args.duration).to.equal(offerDuration);
      
      // Check that user has 200 USDC less in their balance in the Bank contract after creating the offer
      const balance = await bank.read.balancesUSDC([
        walletClient[1].account.address,
      ]);
      expect(balance).to.equal(depositAmount - offerAmount);

      ///// Wallet[0] create offer for his own application to test that borrower can also be a lender and create offer for their own application /////
      const selfOfferAmount = parseUSDC("250");
      const selfOfferInterestRate = 7n;
      const selfOfferDuration = 4n;
      const selfOfferLoanTx = await bank.write.createLoanOffer(
        [applicationId, selfOfferAmount, selfOfferInterestRate, selfOfferDuration],
        {
          account: walletClient[0].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: selfOfferLoanTx });

      // Check create offer event emitted for self offer
      const selfOfferEvents = await publicClient.getLogs({
        address: bank.address,
        event: parseAbiItem(
          "event CreateLoanOffer(uint indexed offerId, uint indexed applicationId, address indexed lender, uint loanAmount, uint interestRate, uint duration, uint timestamp)",
        ),
      });
      const selfCreateLoanOfferEvent = selfOfferEvents[0];
      console.log("Self CreateLoanOffer Event:", selfCreateLoanOfferEvent);
      expect(selfCreateLoanOfferEvent.args.applicationId).to.equal(applicationId);
      expect(selfCreateLoanOfferEvent.args.lender.toLowerCase()).to.equal(
        walletClient[0].account.address,
      );
      expect(selfCreateLoanOfferEvent.args.loanAmount).to.equal(selfOfferAmount);
      expect(selfCreateLoanOfferEvent.args.interestRate).to.equal(selfOfferInterestRate);
      expect(selfCreateLoanOfferEvent.args.duration).to.equal(selfOfferDuration);

      // Check that borrower usdc balance is not changed
      const borrowerBalance = await bank.read.balancesUSDC([
        walletClient[0].account.address,
      ]);
      expect(borrowerBalance).to.equal(parseUSDC("1000")); // Because borrower has 1000 USDC in the Bank contract from previous tests and creating offer for their own application should not change their balance
    });

    // This test cancel the offer from other,
    // and cancel the offer from the borrower himself
    it("Should cancel a loan offer correctly", async () => {
      // Wallet[1] currently has 200 USDC locked in an offer for the application created in the previous test, the "Should create a loan offer correctly" test make a application
      const offerIdToCancel = 4n; 
      const cancelOfferTx = await bank.write.cancelLoanOffer(
        [offerIdToCancel],
        {
          account: walletClient[1].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: cancelOfferTx });
      // Check wallet[1] usdc balance is refunded after canceling the offer
      const balance = await bank.read.balancesUSDC([
        walletClient[1].account.address,
      ]);
      expect(balance).to.equal(parseUSDC("2000")); // The 200 USDC locked in the offer should be refunded back, so total balance should be back to 2,000 USDC
      // Check cancel offer event emitted
      const events = await publicClient.getLogs({
        address: bank.address,
        event: parseAbiItem(
          "event CancelLoanOffer(uint indexed offerId, address indexed lender, uint timestamp)",
        ),
      });
      const cancelOfferEvent = events[0];
      console.log("CancelLoanOffer Event:", cancelOfferEvent);
      expect(cancelOfferEvent.args.offerId).to.equal(offerIdToCancel);
      expect(cancelOfferEvent.args.lender.toLowerCase()).to.equal(
        walletClient[1].account.address,
      );
      // Check that the canceled offer is marked as deleted in the contract
      const offer = await bank.read.loanOffers([offerIdToCancel]);
      console.log("Canceled Offer:", offer);
      expect(offer[7]).to.equal(true); // isDeleted should be true for the canceled offer

      ////// Wallet[0] cancels the offer they created for their own application /////
      const selfOfferIdToCancel = 5n; // The offer created by wallet[0] for their own application should have ID 5
      const selfCancelOfferTx = await bank.write.cancelLoanOffer(
        [selfOfferIdToCancel],
        {
          account: walletClient[0].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: selfCancelOfferTx });
      // Check cancel offer event emitted for self offer
      const selfCancelOfferEvents = await publicClient.getLogs({
        address: bank.address,
        event: parseAbiItem(
          "event CancelLoanOffer(uint indexed offerId, address indexed lender, uint timestamp)",
        ),
      });
      const selfCancelOfferEvent = selfCancelOfferEvents[0];
      console.log("Self CancelLoanOffer Event:", selfCancelOfferEvent);
      expect(selfCancelOfferEvent.args.offerId).to.equal(selfOfferIdToCancel);
      expect(selfCancelOfferEvent.args.lender.toLowerCase()).to.equal(
        walletClient[0].account.address,
      );
      // Check that the canceled self offer is marked as deleted in the contract
      const selfOffer = await bank.read.loanOffers([selfOfferIdToCancel]);
      console.log("Canceled Self Offer:", selfOffer);
      expect(selfOffer[7]).to.equal(true); // isDeleted should be true for the canceled self offer
      // Check that borrower usdc balance is not changed after canceling self offer 
      const borrowerBalance = await bank.read.balancesUSDC([
        walletClient[0].account.address,
      ]);
      expect(borrowerBalance).to.equal(parseUSDC("1000"));
    });
  });

  // Test accepting a Loan Offer 
  describe("Accept Loan Offer", () => {
    it("Borrower should accept a loan offer correctly", async () => {
      // Create a offer for the existing application from lender wallet[1]
      const offerAmount = parseUSDC("200");
      const offerInterestRate = 7n;
      const offerDuration = 4n;
      const applicationId = 3n;
      const offerLoanTx = await bank.write.createLoanOffer(
        [applicationId, offerAmount, offerInterestRate, offerDuration],
        {
          account: walletClient[1].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: offerLoanTx });
      // Get the offerId from the event emitted
      const offerEvents = await publicClient.getLogs({
        address: bank.address,
        event: parseAbiItem(
          "event CreateLoanOffer(uint indexed offerId, uint indexed applicationId, address indexed lender, uint loanAmount, uint interestRate, uint duration, uint timestamp)",
        ),
      });
      const createLoanOfferEvent = offerEvents[0];
      console.log("CreateLoanOffer Event:", createLoanOfferEvent);
      const offerId = createLoanOfferEvent.args.offerId;
      // Wallet[0] accepts the offer from wallet[1]
      const acceptOfferTx = await bank.write.applyLoanApplication(
        [offerId],
        {
          account: walletClient[0].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: acceptOfferTx });
      // Check accept offer event emitted
      const events = await publicClient.getLogs({
        address: bank.address,
        event: parseAbiItem(
          "event ApplyLoanApplication(uint indexed offerId, uint indexed applicationId, address indexed borrower, address lender, uint loanAmount, uint timestamp)",
        ),
      });
      const acceptOfferEvent = events[0];
      console.log("ApplyLoanApplication Event:", acceptOfferEvent);
      expect(acceptOfferEvent.args.offerId).to.equal(offerId);
      expect(acceptOfferEvent.args.applicationId).to.equal(applicationId);
      expect(acceptOfferEvent.args.borrower.toLowerCase()).to.equal(
        walletClient[0].account.address,
      );
      expect(acceptOfferEvent.args.lender.toLowerCase()).to.equal(
        walletClient[1].account.address,
      );
      expect(acceptOfferEvent.args.loanAmount).to.equal(offerAmount);
      // Check that the offer is marked as deleted in the contract
      const offer = await bank.read.loanOffers([offerId]);
      expect(offer[7]).to.equal(true);

      // Check that borrower received the loan amount in their balance in the Bank contract
      const borrowerBalance = await bank.read.balancesUSDC([
        walletClient[0].account.address,
      ]);
      expect(borrowerBalance).to.equal(parseUSDC("1200")); // Because borrower had 1000 USDC in the Bank contract from previous tests and received 200 USDC from the accepted offer, so total balance should be 1,200 USDC

      // Check that lender has 200 USDC less in their balance in the Bank contract after the offer is accepted
      const lenderBalance = await bank.read.balancesUSDC([
        walletClient[1].account.address,
      ]);
      expect(lenderBalance).to.equal(parseUSDC("1800")); // Because lender had 2,000 USDC in the Bank contract from previous tests and 200 USDC is deducted when the offer is accepted, so total balance should be 1,800 USDC
    
      // Check that new loan nft is created for the accepted offer
      // tokenid is the same as the loanId, and loanId should be 1 for the first accepted offer in the tests
      const loanNFTOwner = await bankNFT.read.ownerOf([1n]);
      expect(loanNFTOwner.toLowerCase()).to.equal(walletClient[1].account.address); // The lender should be the owner of the loan NFT after accepting the offer
    });
  });

  // Test pay Loan
  describe("Pay Loan", () => {
    it("Borrower should pay the loan correctly", async () => {
      // Wallet[0] currently has an active loan from wallet[1] with 200 USDC principal, 7% interest rate and 4 months duration 
      // Total amount to pay should be 200 USDC principal + 200 * 7% * 4 months = 256 USDC
      // Wallet[0] pays the loan with the full amount (principal + interest)
      const loanId = 1n; // The loan created from the accepted offer in the previous test should have ID 1
      const payLoanTx = await bank.write.payLoan(
        [loanId, parseUSDC("100")], 
        {
          account: walletClient[0].account,
        },
      );
      await publicClient.waitForTransactionReceipt({ hash: payLoanTx });
      // Check pay loan event emitted
      const events = await publicClient.getLogs({
        address: bank.address,
        event: parseAbiItem(
          "event PayLoan(uint indexed loanId, address indexed borrower, address indexed lender, uint amount, uint amountPaid, uint256 totalAmountHaveToPay, uint8 loanStatus, uint timestamp)",
        ),
      });
      const payLoanEvent = events[0];
      console.log("PayLoan Event:", payLoanEvent);
      expect(payLoanEvent.args.loanId).to.equal(loanId);
      expect(payLoanEvent.args.borrower.toLowerCase()).to.equal(
        walletClient[0].account.address,
      );
      expect(payLoanEvent.args.lender.toLowerCase()).to.equal(
        walletClient[1].account.address,
      );
      expect(payLoanEvent.args.amount).to.equal(parseUSDC("100"));
      expect(payLoanEvent.args.amountPaid).to.equal(parseUSDC("100"));
      expect(payLoanEvent.args.totalAmountHaveToPay).to.equal(parseUSDC("256")); 
      expect(payLoanEvent.args.loanStatus).to.equal(LoanStatus.ACTIVE); // The loan should still be active because it's not fully paid yet

      // Check that borrower balance is reduced by the amount paid
      const borrowerBalance = await bank.read.balancesUSDC([
        walletClient[0].account.address,
      ]);
      expect(borrowerBalance).to.equal(parseUSDC("1100")); // Because borrower had 1,200 USDC in the Bank contract from previous tests and paid 100 USDC, so total balance should be 1,100 USDC
      // Check that lender balance is increased by the amount paid
      const lenderBalance = await bank.read.balancesUSDC([
        walletClient[1].account.address,
      ]);
      expect(lenderBalance).to.equal(parseUSDC("1900")); // Because lender had 1,800 USDC in the Bank contract from previous tests and received 100 USDC payment, so total balance should be 1,900 USDC
    });
  });

  it("Borrower should pay the remaining loan amount and fully pay off the loan correctly", async () => {
    // Wallet[0] currently has an active loan from wallet[1] with 200 USDC principal, 7% interest rate and 4 months duration 
    // After the previous test, the remaining amount to pay should be 156 USDC
    // Wallet[0] pays the remaining amount to fully pay off the loan
    const loanId = 1n;
    const payLoanTx = await bank.write.endLoan(
      [loanId],
      {
        account: walletClient[0].account,
      },
    );
    await publicClient.waitForTransactionReceipt({ hash: payLoanTx });
    // Check pay loan event emitted
    const events = await publicClient.getLogs({
      address: bank.address,
      event: parseAbiItem(
        "event EndLoan(uint indexed loanId, address indexed borrower, address indexed lender, uint amountPaid, uint amountHaveToPay, uint remainingDebt, uint8 loanStatus, uint timestamp)",
      ),
    });
    const endLoanEvent = events[0];
    console.log("EndLoan Event:", endLoanEvent);
    expect(endLoanEvent.args.loanId).to.equal(loanId);
    expect(endLoanEvent.args.borrower.toLowerCase()).to.equal(
      walletClient[0].account.address,
    );
    expect(endLoanEvent.args.lender.toLowerCase()).to.equal(
      walletClient[1].account.address,
    );
    expect(endLoanEvent.args.amountPaid).to.equal(parseUSDC("256"));
    expect(endLoanEvent.args.amountHaveToPay).to.equal(parseUSDC("256"));
    expect(endLoanEvent.args.remainingDebt).to.equal(parseUSDC("156"));
    expect(endLoanEvent.args.loanStatus).to.equal(LoanStatus.PAID); // The loan should be marked as paid
    // Check that borrower balance is reduced by the amount paid
    const borrowerBalance = await bank.read.balancesUSDC([
      walletClient[0].account.address,
    ]);
    expect(borrowerBalance).to.equal(parseUSDC("944")); // 1100 USDC - 156 USDC = 944 USDC
    // Check that ETH collateral is released back to the borrower after the loan is fully paid off
    const ethBalance = await bank.read.balancesETH([
      walletClient[0].account.address,
    ]);
    expect(ethBalance).to.equal(parseEther("1.5"));

    // Check that the loan NFT is burned after the loan is fully paid off
    const loanNFTOwner = await bankNFT.read.ownerOf([1n]).catch(() => null); // Should revert because the NFT should be burned, so we catch the error and return null
    expect(loanNFTOwner).to.equal(null); // The loan NFT should be burned, so owner should be null
  });

  // 

});

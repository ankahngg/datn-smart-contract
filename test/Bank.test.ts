import { before, beforeEach, describe, it } from "node:test";
import { expect } from "chai";
import hre from "hardhat";
import {
  depositEther,
  depositUSDC,
  mintMockUSDC,
  parseLoan,
  parseUSDC,
} from "./utils.js";
import { parseEther, decodeEventLog, parseEventLogs } from "viem";
import {
  CheckLiquidationResult,
  LiquidateLoanResult,
  Loan,
  LoanApplication,
  PayLoanResult,
} from "./models.js";
import { fail } from "assert";
import { parse } from "path";

const { viem, networkHelpers } = await hre.network.connect({
  network: "hardhatOp",
  chainType: "op",
});

describe("Bank Contract", function () {
  let bank: any;
  let usdc: any;
  let publicClient: any;
  let walletClient: any;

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
      publicClient
    );
    await mintMockUSDC(
      usdc,
      walletClient[1].account.address,
      parseUSDC("2000000"), // 2,000,000 USDC
      publicClient
    );
    await mintMockUSDC(
      usdc,
      walletClient[2].account.address,
      parseUSDC("1000000"), // 1,000,000 USDC
      publicClient
    );
  });

  beforeEach(async function () {
    // Deploy Bank contract
    bank = await viem.deployContract("Bank");
  });

  describe("MockUSDC Tests", () => {
    it("Should mint correct amounts to wallet[0]", async () => {
      const balance = await usdc.read.balanceOf([
        walletClient[0].account.address,
      ]);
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

  describe("Bank Configuration", () => {
    it("Should read USDC_TO_ETH_RATE correctly", async () => {
      const result = await publicClient.readContract({
        address: bank.address,
        abi: bank.abi,
        functionName: "USDC_TO_ETH_RATE",
      });
      expect(result).to.equal(1000n);
    });

    it("Should have correct bank address", async () => {
      expect(bank.address).to.be.a("string");
      expect(bank.address).to.match(/^0x[a-fA-F0-9]{40}$/);
    });
  });

  describe("ETH Deposits and Withdraw", () => {
    it("Should allow ETH deposits, withdraw and update balances", async () => {
      // Deposit 1 ETH
      const depositAmount = parseEther("1");
      const depositTx = await bank.write.depositEther({
        account: walletClient[0].account,
        value: depositAmount,
      });
      await publicClient.waitForTransactionReceipt({ hash: depositTx });
      let balance = await bank.read.balancesETH([
        walletClient[0].account.address,
      ]);
      expect(balance).to.equal(depositAmount);

      // Withdraw 0.5 ETH
      const withdrawAmount = parseEther("0.5");
      const withdrawTx = await bank.write.withdrawEther([withdrawAmount], {
        account: walletClient[0].account,
      });
      await publicClient.waitForTransactionReceipt({ hash: withdrawTx });
      balance = await bank.read.balancesETH([walletClient[0].account.address]);
      expect(balance).to.equal(depositAmount - withdrawAmount);
    });

    it("Should accumulate multiple ETH deposits and withdraws", async () => {
      // First Deposit 1 ETH
      const firstDeposit = parseEther("1");
      const tx1 = await bank.write.depositEther({
        account: walletClient[1].account,
        value: firstDeposit,
      });
      await publicClient.waitForTransactionReceipt({ hash: tx1 });

      // Second Deposit 2 ETH
      const secondDeposit = parseEther("2");
      const tx2 = await bank.write.depositEther({
        account: walletClient[1].account,
        value: secondDeposit,
      });
      await publicClient.waitForTransactionReceipt({ hash: tx2 });

      // Check total balance
      const balance = await bank.read.balancesETH([
        walletClient[1].account.address,
      ]);
      expect(balance).to.equal(firstDeposit + secondDeposit);

      // Withdraw 2.5 ETH
      const withdrawAmount = parseEther("2.5");
      const withdrawTx = await bank.write.withdrawEther([withdrawAmount], {
        account: walletClient[1].account,
      });
      await publicClient.waitForTransactionReceipt({ hash: withdrawTx });

      // Check final balance
      const finalBalance = await bank.read.balancesETH([
        walletClient[1].account.address,
      ]);
      expect(finalBalance).to.equal(
        firstDeposit + secondDeposit - withdrawAmount
      );
    });

    it("Should emit DepositEther event on deposit", async () => {
      const depositAmount = parseEther("0.5");
      const depositTx = await bank.write.depositEther({
        account: walletClient[0].account,
        value: depositAmount,
      });
      const receipt = await publicClient.waitForTransactionReceipt({
        hash: depositTx,
      });

      const eventFound = receipt.logs.some((log: any) => {
        const parsedLog = bank.abi.find(
          (item: any) => item.type === "event" && item.name === "DepositEther"
        );
        if (!parsedLog) return false;
        const decoded = decodeEventLog({
          abi: [parsedLog],
          data: log.data,
          topics: log.topics,
        }) as { args: { user: string; amount: bigint } };
        // console.log("parsedLog:", parsedLog);
        // console.log("decoded:", decoded);
        // console.log("user:", decoded?.args.user);
        // console.log("amount:", decoded?.args.amount);

        return (
          decoded &&
          decoded.args.user === walletClient[0].account.address &&
          decoded.args.amount === depositAmount
        );
      });
    });
  });

    describe("USDC Deposits and Withdraw", () => {
      it("Should allow USDC deposits, withdraw and update balances", async () => {
        
        const depositAmount = parseUSDC("1000"); // 1,000 USDC with 6 decimals
        // Approve USDC transfer
        console.log("Approving USDC transfer...");
        const approveTx = await usdc.write.approve(
          [bank.address, depositAmount],
          {
            account: walletClient[0].account,
          }
        );
        await publicClient.waitForTransactionReceipt({ hash: approveTx });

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
        
        await publicClient.waitForTransactionReceipt({ hash: depositTx });
        console.log("Checking USDC balance in Bank...");
        let balance = await bank.read.balancesUSDC([
          walletClient[0].account.address,
        ]);
        expect(balance).to.equal(depositAmount);

        // Withdraw 500 USDC
        const withdrawAmount = parseUSDC("500");
        const withdrawTx = await bank.write.withdrawUSDC([withdrawAmount], {
          account: walletClient[0].account,
        });
        await publicClient.waitForTransactionReceipt({ hash: withdrawTx });
        balance = await bank.read.balancesUSDC([walletClient[0].account.address]);
        expect(balance).to.equal(depositAmount - withdrawAmount);
      });

      it("Should accumulate multiple USDC deposits and withdraws", async () => {
        // First Deposit 1000 USDC
        const firstDeposit = parseUSDC("1000");
        const approveTx1 = await usdc.write.approve(
          [bank.address, firstDeposit],
          {
            account: walletClient[1].account,
          }
        );
        await publicClient.waitForTransactionReceipt({ hash: approveTx1 });
        const tx1 = await bank.write.depositUSDC([firstDeposit], {
          account: walletClient[1].account,
        });
        await publicClient.waitForTransactionReceipt({ hash: tx1 });

        // Second Deposit 2000 USDC
        const secondDeposit = parseUSDC("2000");
        const approveTx2 = await usdc.write.approve(
          [bank.address, secondDeposit],
          {
            account: walletClient[1].account,
          }
        );
        await publicClient.waitForTransactionReceipt({ hash: approveTx2 });
        const tx2 = await bank.write.depositUSDC([secondDeposit], {
          account: walletClient[1].account,
        });
        await publicClient.waitForTransactionReceipt({ hash: tx2 });

        // Check total balance
        const balance = await bank.read.balancesUSDC([
          walletClient[1].account.address,
        ]);
        expect(balance).to.equal(firstDeposit + secondDeposit);

        // Withdraw 2500 USDC
        const withdrawAmount = parseUSDC("2500");
        const withdrawTx = await bank.write.withdrawUSDC([withdrawAmount], {
          account: walletClient[1].account,
        });
        await publicClient.waitForTransactionReceipt({ hash: withdrawTx });

        // Check final balance
        const finalBalance = await bank.read.balancesUSDC([
          walletClient[1].account.address,
        ]);
        expect(finalBalance).to.equal(
          firstDeposit + secondDeposit - withdrawAmount
        );
      });
    
    });

  describe("Loan Application", () => {
    it("Should create a loan application and store it correctly", async () => {
      //console.log("Current Ether balance in Bank:", await bank.read.balancesETH([walletClient[0].account.address]));
      await depositEther(
        bank,
        walletClient[0].account,
        parseEther("2"),
        publicClient
      );
      await depositUSDC(
        bank,
        usdc,
        walletClient[0].account,
        parseUSDC("1000"),
        publicClient
      );

      const durationInMonths: BigInt = 6n;
      const interestRatePerMonth: BigInt = 1n; // 1%
      const creditAmount = parseUSDC("500"); // 500 USDC
      const ethCollateral = parseEther("1"); // 1 ETH as collateral

      const tx = await bank.write.createLoanApplication(
        [durationInMonths, interestRatePerMonth, creditAmount, ethCollateral], // Pass as array, not object
        {
          account: walletClient[0].account,
        }
      );

      await publicClient.waitForTransactionReceipt({ hash: tx });

      // Verify loan application was created
      const application = await bank.read.loanApplications([1n]);
      expect(application).to.exist;
    });

    it("Should reject loan application without sufficient USDC balance for fee", async () => {
      await depositEther(
        bank,
        walletClient[0].account,
        parseEther("2"),
        publicClient
      );
      // Note: Not depositing USDC to walletClient[0]
      const durationInMonths: BigInt = 6n;
      const interestRatePerMonth: BigInt = 1n;
      const creditAmount = parseUSDC("500");
      const ethCollateral = parseEther("1"); // 1 ETH as collateral
      try {
        const tx = await bank.write.createLoanApplication(
          [durationInMonths, interestRatePerMonth, creditAmount, ethCollateral],
          {
            account: walletClient[0].account,
          }
        );
        await publicClient.waitForTransactionReceipt({ hash: tx });
        fail("Expected error was not thrown");
      } catch (error: any) {
        expect(error.message).to.include(
          "Insufficient USDC balance to create loan application"
        );
      }
    });

    it("Should reject loan application with insufficient collateral", async () => {
      await depositEther(
        bank,
        walletClient[0].account,
        parseEther("1"),
        publicClient
      );
      await depositUSDC(
        bank,
        usdc,
        walletClient[0].account,
        parseUSDC("1000"),
        publicClient
      );

      const durationInMonths: BigInt = 6n;
      const interestRatePerMonth: BigInt = 1n;
      const creditAmount = parseUSDC("500");
      const ethCollateral = parseEther("2"); // 2 ETH as collateral

      try {
        const tx = await bank.write.createLoanApplication(
          [durationInMonths, interestRatePerMonth, creditAmount, ethCollateral],
          {
            account: walletClient[0].account,
          }
        );
        await publicClient.waitForTransactionReceipt({ hash: tx });
        fail("Expected error was not thrown");
      } catch (error: any) {
        expect(error.message).to.include(
          "Insufficient ETH balance for collateral"
        );
      }
    });

    it("Should reject loan application exceeding LTV", async () => {
      await depositEther(
        bank,
        walletClient[0].account,
        parseEther("2"),
        publicClient
      );
      await depositUSDC(
        bank,
        usdc,
        walletClient[0].account,
        parseUSDC("1000"),
        publicClient
      );

      const durationInMonths: BigInt = 6n;
      const interestRatePerMonth: BigInt = 1n;
      const creditAmount = parseUSDC("2000"); // 2000 USDC
      const ethCollateral = parseEther("1"); // 1 ETH as collateral

      let errorCaught = false;
      try {
        const tx = await bank.write.createLoanApplication(
          [durationInMonths, interestRatePerMonth, creditAmount, ethCollateral],
          {
            account: walletClient[0].account,
          }
        );
        await publicClient.waitForTransactionReceipt({ hash: tx });
        fail("Expected error was not thrown");
      } catch (error: any) {
        errorCaught = true;
        expect(error.message).to.include("Credit amount exceeds max");
      }
    });

    it("Should reject loan apllication with zero interest rate", async () => {
      await depositEther(
        bank,
        walletClient[0].account,
        parseEther("2"),
        publicClient
      );
      await depositUSDC(
        bank,
        usdc,
        walletClient[0].account,
        parseUSDC("1000"),
        publicClient
      );

      const durationInMonths: BigInt = 6n;
      const interestRatePerMonth: BigInt = 0n;
      const creditAmount = parseUSDC("500");
      const ethCollateral = parseEther("1"); // 1 ETH as collateral

      try {
        const tx = await bank.write.createLoanApplication(
          [durationInMonths, interestRatePerMonth, creditAmount, ethCollateral],
          {
            account: walletClient[0].account,
          }
        );
        await publicClient.waitForTransactionReceipt({ hash: tx });
        fail("Expected error was not thrown");
      } catch (error: any) {
        expect(error.message).to.include(
          "Interest rate must be greater than 0"
        );
      }
    });

    it("Should reject loan application with high interest rate", async () => {
      await depositEther(
        bank,
        walletClient[0].account,
        parseEther("2"),
        publicClient
      );
      await depositUSDC(
        bank,
        usdc,
        walletClient[0].account,
        parseUSDC("1000"),
        publicClient
      );
      const durationInMonths: BigInt = 6n;
      const interestRatePerMonth: BigInt = 10n;
      const creditAmount = parseUSDC("500");
      const ethCollateral = parseEther("1"); // 1 ETH as collateral

      try {
        const tx = await bank.write.createLoanApplication(
          [durationInMonths, interestRatePerMonth, creditAmount, ethCollateral],
          {
            account: walletClient[0].account,
          }
        );
        await publicClient.waitForTransactionReceipt({ hash: tx });
        fail("Expected error was not thrown");
      } catch (error: any) {
        expect(error.message).to.include(
          "Interest rate must be less than or equal to 5%"
        );
      }
    });

    it("Should reject loan application with zero credit amount", async () => {
      await depositEther(
        bank,
        walletClient[0].account,
        parseEther("2"),
        publicClient
      );
      await depositUSDC(
        bank,
        usdc,
        walletClient[0].account,
        parseUSDC("1000"),
        publicClient
      );
      const durationInMonths: BigInt = 6n;
      const interestRatePerMonth: BigInt = 1n;
      const creditAmount = 0n;
      const ethCollateral = parseEther("1"); // 1 ETH as collateral
      try {
        const tx = await bank.write.createLoanApplication(
          [durationInMonths, interestRatePerMonth, creditAmount, ethCollateral],
          {
            account: walletClient[0].account,
          }
        );
        await publicClient.waitForTransactionReceipt({ hash: tx });
        fail("Expected error was not thrown");
      } catch (error: any) {
        expect(error.message).to.include(
          "Credit amount must be greater than 0"
        );
      }
    });

    it("Should reject loan application with low duration", async () => {
      await depositEther(
        bank,
        walletClient[0].account,
        parseEther("2"),
        publicClient
      );
      await depositUSDC(
        bank,
        usdc,
        walletClient[0].account,
        parseUSDC("1000"),
        publicClient
      );
      const durationInMonths: BigInt = 0n;
      const interestRatePerMonth: BigInt = 1n;
      const creditAmount = parseUSDC("500");
      const ethCollateral = parseEther("1"); // 1 ETH as collateral
      try {
        const tx = await bank.write.createLoanApplication(
          [durationInMonths, interestRatePerMonth, creditAmount, ethCollateral],
          {
            account: walletClient[0].account,
          }
        );
        await publicClient.waitForTransactionReceipt({ hash: tx });
        fail("Expected error was not thrown");
      } catch (error: any) {
        expect(error.message).to.include("Duration must be at least 3 months");
      }
    });

    it("Should emit LoanApplicationCreated event on successful application", async () => {
      await depositEther(
        bank,
        walletClient[0].account,
        parseEther("2"),
        publicClient
      );
      await depositUSDC(
        bank,
        usdc,
        walletClient[0].account,
        parseUSDC("1000"),
        publicClient
      );
      const durationInMonths: BigInt = 6n;
      const interestRatePerMonth: BigInt = 1n;
      const creditAmount = parseUSDC("500");
      const ethCollateral = parseEther("1"); // 1 ETH as collateral
      const tx = await bank.write.createLoanApplication(
        [durationInMonths, interestRatePerMonth, creditAmount, ethCollateral],
        {
          account: walletClient[0].account,
        }
      );
      const receipt = await publicClient.waitForTransactionReceipt({
        hash: tx,
      });

      const eventLogs = parseEventLogs({
        abi: bank.abi,
        logs: receipt.logs,
        eventName: "LoanApplicationCreated",
      }) as unknown as { args: LoanApplication }[];

      // console.log("Parsed LoanApplicationCreated event logs:", eventLogs);
      expect(eventLogs.length).to.be.greaterThan(0);
      const application = eventLogs[0].args;
      // console.log("LoanApplicationCreated event args:", application);
      expect(application.borrower_public_key.toLowerCase()).to.equal(
        walletClient[0].account.address.toLowerCase()
      );
      expect(application.duration_in_months).to.equal(durationInMonths);
      expect(application.interest_rate_per_month).to.equal(
        interestRatePerMonth
      );
      expect(application.credit_amount).to.equal(creditAmount);
      expect(application.eth_collateral_amount).to.equal(ethCollateral);
    });

    it("Should cancel a loan application correctly", async () => {
      await depositEther(
        bank,
        walletClient[0].account,
        parseEther("2"),
        publicClient
      );
      await depositUSDC(
        bank,
        usdc,
        walletClient[0].account,
        parseUSDC("1000"),
        publicClient
      );
      const durationInMonths: BigInt = 6n;
      const interestRatePerMonth: BigInt = 1n;
      const creditAmount = parseUSDC("500");
      const ethCollateral = parseEther("1"); // 1 ETH as collateral

      // Create the loan application 1
      var tx = await bank.write.createLoanApplication(
        [durationInMonths, interestRatePerMonth, creditAmount, ethCollateral],
        {
          account: walletClient[0].account,
        }
      );
      await publicClient.waitForTransactionReceipt({ hash: tx });

      // Get the first created application
      console.log("Fetching created application 1...");
      let application1 = await bank.read.loanApplications([1n]);
      expect(application1).to.exist;

      // Create the loan application 2
      tx = await bank.write.createLoanApplication(
        [durationInMonths, interestRatePerMonth, creditAmount, ethCollateral],
        {
          account: walletClient[0].account,
        }
      );
      await publicClient.waitForTransactionReceipt({ hash: tx });

      // Get the second created application
      console.log("Fetching created application 2...");
      let application2 = await bank.read.loanApplications([2n]);
      expect(application2).to.exist;

      // Cancel the loan application1 with error from another user
      console.log("Attempting to cancel application 1 from another user...");
      try {
        const cancelTx = await bank.write.cancelLoanApplication([0n], {
          account: walletClient[1].account,
        });
        await publicClient.waitForTransactionReceipt({ hash: cancelTx });
        fail(
          "Expected error (Only borrower can cancel the application) was not thrown"
        );
      } catch (error: any) {
        expect(error.message).to.include(
          "Only borrower can cancel the application"
        );
      }

      // Cancel the loan application1 with in correct id
      console.log("Attempting to cancel application 1 with incorrect id...");
      try {
        const cancelTx = await bank.write.cancelLoanApplication([5n], {
          account: walletClient[0].account,
        });
        await publicClient.waitForTransactionReceipt({ hash: cancelTx });
        fail("Expected error (Invalid application id) was not thrown");
      } catch (error: any) {
        expect(error.message).to.include("Invalid application id");
      }

      // Cancel the loan application1 correctly
      const cancelTx = await bank.write.cancelLoanApplication([0n], {
        account: walletClient[0].account,
      });
      await publicClient.waitForTransactionReceipt({ hash: cancelTx });
      // Verify the application1 is cancelled
      console.log("Verifying cancelled application 1...");
      const application1_index = await bank.read.getApplicationLoanIndex([0n]);
      expect(application1_index).to.equal(0n); // Should be removed from index map

      // Verify the application2 still exists
      console.log("Verifying existing application 2...");
      const application2_index = await bank.read.getApplicationLoanIndex([1n]);
      expect(application2_index).to.not.equal(0n); // Should still exist (!= 0)

      // Expect Eth collateral to be refunded
      const ethBalanceAfterCancel = await bank.read.balancesETH([
        walletClient[0].account.address,
      ]);
      // 2 ETH deposited - 2 ETH collateral + 1 ETH refunded = 1 ETH
      expect(ethBalanceAfterCancel).to.be.equal(parseEther("1"));
    });

    it("Should emit LoanApplicationCancelled event on successful cancellation", async () => {
      await depositEther(
        bank,
        walletClient[0].account,
        parseEther("2"),
        publicClient
      );
      await depositUSDC(
        bank,
        usdc,
        walletClient[0].account,
        parseUSDC("1000"),
        publicClient
      );
      const durationInMonths: BigInt = 6n;
      const interestRatePerMonth: BigInt = 1n;
      const creditAmount = parseUSDC("500");
      const ethCollateral = parseEther("1"); // 1 ETH as collateral
      // Create the loan application
      var tx = await bank.write.createLoanApplication(
        [durationInMonths, interestRatePerMonth, creditAmount, ethCollateral],
        {
          account: walletClient[0].account,
        }
      );
      await publicClient.waitForTransactionReceipt({ hash: tx });
      // Cancel the loan application
      const cancelTx = await bank.write.cancelLoanApplication([0n], {
        account: walletClient[0].account,
      });
      const receipt = await publicClient.waitForTransactionReceipt({
        hash: cancelTx,
      });
      const eventLogs = parseEventLogs({
        abi: bank.abi,
        logs: receipt.logs,
        eventName: "CancelLoanApplication",
      }) as unknown as { args: { application_id: number; borrower: string } }[];
      //console.log("Parsed CancelLoanApplication event logs:", eventLogs);

      expect(eventLogs.length).to.be.greaterThan(0);
      const application = eventLogs[0].args;
      //console.log("CancelLoanApplication event args:", application);
      expect(application.application_id).to.equal(0n);
      expect(application.borrower.toLowerCase()).to.equal(
        walletClient[0].account.address.toLowerCase()
      );
    });
  });

  describe("Apply Loan Application", () => {
    beforeEach(async function () {
      // Setup borrower use walletClient[1]
      await depositEther(
        bank,
        walletClient[1].account,
        parseEther("2"),
        publicClient
      );
      await depositUSDC(
        bank,
        usdc,
        walletClient[1].account,
        parseUSDC("1000"),
        publicClient
      );
      const durationInMonths: BigInt = 6n;
      const interestRatePerMonth: BigInt = 1n;
      const creditAmount = parseUSDC("500");
      const ethCollateral = parseEther("1"); // 1 ETH as collateral
      // Create the loan application
      var tx = await bank.write.createLoanApplication(
        [durationInMonths, interestRatePerMonth, creditAmount, ethCollateral],
        {
          account: walletClient[1].account,
        }
      );
      await publicClient.waitForTransactionReceipt({ hash: tx });
    });

    it("Should apply a loan application correctly", async () => {
      // Setup lender use walletClient[2]
      await depositUSDC(
        bank,
        usdc,
        walletClient[2].account,
        parseUSDC("10000"),
        publicClient
      );
      // Apply the loan application
      const tx = await bank.write.applyLoanApplication([0n], {
        account: walletClient[2].account,
      });
      await publicClient.waitForTransactionReceipt({ hash: tx });
      // Verify loan is created
      console.log("Verifying loan is created...");
      const loan = await bank.read.loans([1n]);
      const parsedLoan: Loan = parseLoan(loan);
      expect(parsedLoan).to.exist;
      //console.log("parsedLoan details:", parsedLoan);
      expect(parsedLoan.borrower_public_key.toLowerCase()).to.equal(
        walletClient[1].account.address.toLowerCase()
      );
      expect(parsedLoan.lender_public_key.toLowerCase()).to.equal(
        walletClient[2].account.address.toLowerCase()
      );

      // Verify borrower's USDC balance increased
      console.log("Verifying borrower's USDC balance...");
      const borrowerUSDCBalance = await bank.read.getBalanceUSDC({
        account: walletClient[1].account,
      });
      expect(borrowerUSDCBalance).to.equal(parseUSDC("1499")); // 1000 initial + 500 loan - 1 create application fee

      // Verify lender's USDC balance decreased
      console.log("Verifying lender's USDC balance...");
      const lenderUSDCBalance = await bank.read.getBalanceUSDC({
        account: walletClient[2].account,
      });
      expect(lenderUSDCBalance).to.equal(parseUSDC("9499")); // 10000 initial - 500 loan - 1 apply application fee
    });

    it("Should emit ApllyLoanApplication event on successful loan application", async () => {
      // Setup lender use walletClient[2]
      await depositUSDC(
        bank,
        usdc,
        walletClient[2].account,
        parseUSDC("10000"),
        publicClient
      );
      // Apply the loan application
      const tx = await bank.write.applyLoanApplication([0n], {
        account: walletClient[2].account,
      });
      const receipt = await publicClient.waitForTransactionReceipt({
        hash: tx,
      });
      const eventLogs = parseEventLogs({
        abi: bank.abi,
        logs: receipt.logs,
        eventName: "ApllyLoanApplication",
      }) as unknown as { args: Loan }[];
      // console.log("Parsed LoanCreated event logs:", eventLogs);
      expect(eventLogs.length).to.be.greaterThan(0);
      const loan = eventLogs[0].args;
      //console.log("Loan Aplly event args:", loan);
      expect(loan.borrower_public_key.toLowerCase()).to.equal(
        walletClient[1].account.address.toLowerCase()
      );
      expect(loan.lender_public_key.toLowerCase()).to.equal(
        walletClient[2].account.address.toLowerCase()
      );
      expect(loan.credit_amount).to.equal(parseUSDC("500"));
      expect(loan.eth_collateral_amount).to.equal(parseEther("1"));
      expect(loan.duration_in_months).to.equal(6n);
      expect(loan.interest_rate_per_month).to.equal(1n);
    });
  });

  describe("Pay Loan", () => {
    beforeEach(async function () {
      // Setup borrower use walletClient[1]
      await depositEther(
        bank,
        walletClient[1].account,
        parseEther("2"),
        publicClient
      );
      await depositUSDC(
        bank,
        usdc,
        walletClient[1].account,
        parseUSDC("10000"),
        publicClient
      );
      const durationInMonths: BigInt = 10n;
      const interestRatePerMonth: BigInt = 1n;
      const creditAmount = parseUSDC("1000");
      const ethCollateral = parseEther("2");
      // Create the loan application
      var tx = await bank.write.createLoanApplication(
        [durationInMonths, interestRatePerMonth, creditAmount, ethCollateral],
        { account: walletClient[1].account }
      );
      await publicClient.waitForTransactionReceipt({ hash: tx });

      // Setup lender use walletClient[2]
      await depositUSDC(
        bank,
        usdc,
        walletClient[2].account,
        parseUSDC("10000"),
        publicClient
      );
      // Apply the loan application
      tx = await bank.write.applyLoanApplication([0n], {
        account: walletClient[2].account,
      });
      await publicClient.waitForTransactionReceipt({ hash: tx });
    });
    it("Should pay loan correctly", async () => {
      // Pass time to accrue some interest (1 month)
      await networkHelpers.time.increase(30 * 24 * 60 * 60); // Increase by 30 days
      // Pay the loan
      const payAmount = parseUSDC("150");
      const tx = await bank.write.payLoan([0n, payAmount], {
        account: walletClient[1].account,
      });
      const receipt = await publicClient.waitForTransactionReceipt({
        hash: tx,
      });

      // check debug events
      const eventDebugLogs = parseEventLogs({
        abi: bank.abi,
        logs: receipt.logs,
        eventName: "Debug",
      }) as unknown as { args: { val: bigint } }[];

      // console.log("Debug :", eventDebugLogs[0].args.val);

      //check events
      const eventLogs = parseEventLogs({
        abi: bank.abi,
        logs: receipt.logs,
        eventName: "PayLoan",
      }) as unknown as { args: PayLoanResult }[];
      expect(eventLogs.length).to.be.greaterThan(0);
      const payLoanEvent = eventLogs[0].args;
      // console.log("PayLoan event args:", payLoanEvent);
      expect(payLoanEvent.loan_id).to.equal(0n);
      expect(payLoanEvent.borrower.toLowerCase()).to.equal(
        walletClient[1].account.address.toLowerCase()
      );
      expect(payLoanEvent.lender.toLowerCase()).to.equal(
        walletClient[2].account.address.toLowerCase()
      );
      expect(payLoanEvent.credit_threshold).equal(parseUSDC("900"));
      expect(payLoanEvent.amount).to.lessThan(parseUSDC("150"));
      expect(payLoanEvent.payment_type).to.equal(0n); // regular payment
    });

    it("Should pay to threshold correctly", async () => {
      // Pass time to accrue some interest (1 month)
      await networkHelpers.time.increase(30 * 24 * 60 * 60);
      // Pay the loan to threshold
      const tx = await bank.write.payToThreshold([0n], {
        account: walletClient[1].account,
      });
      const receipt = await publicClient.waitForTransactionReceipt({
        hash: tx,
      });

      //check events
      const eventLogs = parseEventLogs({
        abi: bank.abi,
        logs: receipt.logs,
        eventName: "PayLoan",
      }) as unknown as { args: PayLoanResult }[];
      expect(eventLogs.length).to.be.greaterThan(0);
      const payLoanEvent = eventLogs[0].args;
      console.log("PayLoan event args:", payLoanEvent);
      expect(payLoanEvent.loan_id).to.equal(0n);
      expect(payLoanEvent.borrower.toLowerCase()).to.equal(
        walletClient[1].account.address.toLowerCase()
      );
      expect(payLoanEvent.lender.toLowerCase()).to.equal(
        walletClient[2].account.address.toLowerCase()
      );
      expect(payLoanEvent.credit_threshold).equal(parseUSDC("900"));
      expect(payLoanEvent.amount).greaterThan(parseUSDC("100"));
      expect(payLoanEvent.payment_type).to.equal(1n); // pay to threshold
    });

    it("Should Prepay loan correctly", async () => {
      // Pass time to accrue some interest (1 month)
      // await networkHelpers.time.increase(30 * 24 * 60 * 60);
      // Prepay the loan
      const tx = await bank.write.prePayLoan([0n], {
        account: walletClient[1].account,
      });
      const receipt = await publicClient.waitForTransactionReceipt({
        hash: tx,
      });

      // //check debug events
      // const eventDebugLogs = parseEventLogs({
      //   abi: bank.abi,
      //   logs: receipt.logs,
      //   eventName: "Debug",
      // }) as unknown as { args: { val: bigint } }[];
      // console.log("Debug :", eventDebugLogs[0].args.val);

      //check events
      const eventLogs = parseEventLogs({
        abi: bank.abi,
        logs: receipt.logs,
        eventName: "PayLoan",
      }) as unknown as { args: PayLoanResult }[];
      expect(eventLogs.length).to.be.greaterThan(0);
      const prepayLoanEvent = eventLogs[0].args;
      console.log("PrepayLoan event args:", prepayLoanEvent);
      expect(prepayLoanEvent.loan_id).to.equal(0n);
      expect(prepayLoanEvent.borrower.toLowerCase()).to.equal(
        walletClient[1].account.address.toLowerCase()
      );
      expect(prepayLoanEvent.lender.toLowerCase()).to.equal(
        walletClient[2].account.address.toLowerCase()
      );
      expect(prepayLoanEvent.amount).greaterThan(parseUSDC("1000"));
      expect(prepayLoanEvent.amount).lessThan(parseUSDC("1100"));
      expect(prepayLoanEvent.payment_type).to.equal(2n); // prepay

      // Check loan is deleted
      console.log("Verifying loan is deleted after prepay...");
      const loan = await bank.read.getLoanIndex([0n]);
      expect(loan).to.equal(0n); // loan should be deleted

      // Check ether collateral refunded
      console.log("Verifying borrower's ETH balance...");
      const borrowerETHBalance = await bank.read.balancesETH([
        walletClient[1].account.address,
      ]);
      expect(borrowerETHBalance).to.equal(parseEther("2")); // 2 ETH deposited - 0 ETH collateral

      // Verify borrower's USDC balance decreased
      console.log("Verifying borrower's USDC balance...");
      const borrowerUSDCBalance = await bank.read.getBalanceUSDC({
        account: walletClient[1].account,
      });
      expect(borrowerUSDCBalance).to.be.lessThan(parseUSDC("10000")); // 10000 initial - interest + fees
    });
  });

  // describe("Liquidate Loan", () => {
  //   beforeEach(async function () {
  //     // Setup borrower use walletClient[1]
  //     await depositEther(
  //       bank,
  //       walletClient[1].account,
  //       parseEther("2"),
  //       publicClient
  //     );
  //     await depositUSDC(
  //       bank,
  //       usdc,
  //       walletClient[1].account,
  //       parseUSDC("10000"),
  //       publicClient
  //     );
  //     const durationInMonths: BigInt = 10n;
  //     const interestRatePerMonth: BigInt = 5n;
  //     const creditAmount = parseUSDC("1000");
  //     const ethCollateral = parseEther("1.5");
  //     // Create the loan application
  //     var tx = await bank.write.createLoanApplication(
  //       [durationInMonths, interestRatePerMonth, creditAmount, ethCollateral],
  //       {
  //         account: walletClient[1].account,
  //       }
  //     );
  //     await publicClient.waitForTransactionReceipt({ hash: tx });

  //     // Setup lender use walletClient[2]
  //     await depositUSDC(
  //       bank,
  //       usdc,
  //       walletClient[2].account,
  //       parseUSDC("10000"),
  //       publicClient
  //     );
  //     // Apply the loan application
  //     var tx = await bank.write.applyLoanApplication([0n], {
  //       account: walletClient[2].account,
  //     });
  //     await publicClient.waitForTransactionReceipt({ hash: tx });
  //   });
  //   it("Should check liquaidation condition correctly", async () => {
  //     // Pass time to accrue some interest (6 months)
  //     await networkHelpers.time.increase(6 * 30 * 24 * 60 * 60); // Increase by 6 months
  //     // Check if loan is liquidatable
  //     const tx = await bank.write.checkLiquidation([0n], {
  //       account: walletClient[2].account,
  //     });
  //     const receipt = await publicClient.waitForTransactionReceipt({
  //       hash: tx,
  //     });

  //     // check debug events
  //     const eventDebugLogs = parseEventLogs({
  //       abi: bank.abi,
  //       logs: receipt.logs,
  //       eventName: "Debug",
  //     }) as unknown as { args: { val: bigint } }[];
  //     console.log("Debug :", eventDebugLogs[0].args.val);

  //     //check events
  //     const eventLogs = parseEventLogs({
  //       abi: bank.abi,
  //       logs: receipt.logs,
  //       eventName: "CheckLiquidation",
  //     }) as unknown as { args: CheckLiquidationResult }[];
  //     expect(eventLogs.length).to.be.greaterThan(0);
  //     const checkLiquidationEvent = eventLogs[0].args;
  //     console.log("CheckLiquidation event args:", checkLiquidationEvent);
  //     expect(checkLiquidationEvent.loan_id).to.equal(0n);
  //     expect(checkLiquidationEvent.is_liquidated).to.equal(true);
  //     expect(checkLiquidationEvent.total_debt_left).greaterThan(
  //       parseUSDC("1000")
  //     );
  //   });

  //   it("Should liquidate loan correctly", async () => {
  //     // Pass time to accrue some interest (6 months)
  //     await networkHelpers.time.increase(6 * 30 * 24 * 60 * 60);

  //     // Check loan liquidation condition first
  //     const checkTx = await bank.write.checkLiquidation([0n], {
  //       account: walletClient[2].account,
  //     });
  //     await publicClient.waitForTransactionReceipt({ hash: checkTx });

  //     // Liquidate the loan
  //     const tx = await bank.write.liquidateLoan([0n, parseUSDC("500")], {
  //       account: walletClient[2].account,
  //     });
  //     const receipt = await publicClient.waitForTransactionReceipt({
  //       hash: tx,
  //     });
  //     //check events
  //     const eventLogs = parseEventLogs({
  //       abi: bank.abi,
  //       logs: receipt.logs,
  //       eventName: "LiquidateLoan",
  //     }) as unknown as { args: LiquidateLoanResult }[];
  //     expect(eventLogs.length).to.be.greaterThan(0);
  //     const liquidateLoanEvent = eventLogs[0].args;
  //     console.log("LiquidateLoan event args:", liquidateLoanEvent);
  //     expect(liquidateLoanEvent.loan_id).to.equal(0n);
  //     expect(liquidateLoanEvent.amount).to.equal(parseUSDC("500"));
  //     expect(liquidateLoanEvent.eth_collateral_received).to.be.greaterThan(
  //       parseEther("0.5")
  //     );

      
  //   });
  // });
});

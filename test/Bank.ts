import { before, beforeEach, describe, it } from "node:test";
import { expect } from "chai";
import hre from "hardhat";
import { mintMockUSDC } from "./utils.js";
import { parseEther, decodeEventLog } from "viem";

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
    await mintMockUSDC(
      usdc,
      walletClient[0].account.address,
      1_000_000_000_000n,
      publicClient
    );
    await mintMockUSDC(
      usdc,
      walletClient[1].account.address,
      2_000_000_000_000n,
      publicClient
    );

    // Deploy Bank contract
    bank = await viem.deployContract("Bank");
  });

  beforeEach(async function () {});

  describe("MockUSDC Tests", () => {
    it("Should mint correct amounts to wallet[0]", async () => {
      const balance = await usdc.read.balanceOf([
        walletClient[0].account.address,
      ]);
      expect(balance).to.equal(1_000_000_000_000n);
    });

    it("Should mint correct amounts to wallet[1]", async () => {
      const balance = await usdc.read.balanceOf([
        walletClient[1].account.address,
      ]);
      expect(balance).to.equal(2_000_000_000_000n);
    });

    it("Should have correct total supply", async () => {
      const totalSupply = await usdc.read.totalSupply();
      expect(totalSupply).to.equal(3_000_000_000_000n);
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

  describe("ETH Deposits", () => {
    it("Should allow ETH deposits and update balances", async () => {
      const depositAmount = parseEther("1"); // 0.001 ETH

      const depositTx = await bank.write.depositEther({
        account: walletClient[0].account,
        value: depositAmount,
      });
      await publicClient.waitForTransactionReceipt({ hash: depositTx });

      const balance = await bank.read.balancesETH([
        walletClient[0].account.address,
      ]);
      expect(balance).to.equal(depositAmount);
    });

    it("Should accumulate multiple ETH deposits", async () => {
      const firstDeposit = parseEther("1");
      const secondDeposit = parseEther("2");

      const tx1 = await bank.write.depositEther({
        account: walletClient[1].account,
        value: firstDeposit,
      });
      await publicClient.waitForTransactionReceipt({ hash: tx1 });

      const tx2 = await bank.write.depositEther({
        account: walletClient[1].account,
        value: secondDeposit,
      });
      await publicClient.waitForTransactionReceipt({ hash: tx2 });

      const balance = await bank.read.balancesETH([
        walletClient[1].account.address,
      ]);
      expect(balance).to.equal(firstDeposit + secondDeposit);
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
        console.log("parsedLog:", parsedLog);
        console.log("decoded:", decoded);
        console.log("user:", decoded?.args.user);
        console.log("amount:", decoded?.args.amount);
        
        return (
          decoded &&
          decoded.args.user === walletClient[0].account.address &&
          decoded.args.amount === depositAmount
        );
      });
    });
  });


  
});

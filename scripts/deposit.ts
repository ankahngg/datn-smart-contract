import { network } from "hardhat";

async function main() {
  const { viem } = await network.connect({
    network: "localhost",
    chainType: "op",
  });

  console.log("Sending transaction using the OP chain type");

  const publicClient = await viem.getPublicClient();
  const [walletClient] = await viem.getWalletClients();

  const bank = await viem.getContractAt(
      "Bank",
      "0x5FbDB2315678afecb367f032d93F642f64180aa3"
  );
  console.log("Connect to bank");

  const depositTx = await bank.write.deposit({
    account: walletClient.account,
    value: 1_000_000_000_000_000n, // 0.001 ETH
  });

  await publicClient.waitForTransactionReceipt({ hash: depositTx });
  console.log("Deposit tx:", depositTx);

  console.log("Bank at:", bank.address);
  console.log("Wallet:", walletClient.account.address);
}

main().catch(console.error);

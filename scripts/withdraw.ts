import { network } from "hardhat";

async function main() {
  const { viem } = await network.connect({
    network: "localhost",
    chainType: "op",
  });

  console.log("Sending transaction using the OP chain type");

  const bank = await viem.getContractAt(
    "Bank",
    "0x5FbDB2315678afecb367f032d93F642f64180aa3"
  );
  console.log("Connect to bank");

  const publicClient = await viem.getPublicClient();
  const [walletClient] = await viem.getWalletClients();

  const withdrawTx = await bank.write.withdraw([500_000_000_000_000n], {
    account: walletClient.account,
  });

  await publicClient.waitForTransactionReceipt({ hash: withdrawTx });
  console.log("Deposit tx:", withdrawTx);

  console.log("Bank at:", bank.address);
  console.log("Wallet:", walletClient.account.address);
}

main().catch(console.error);

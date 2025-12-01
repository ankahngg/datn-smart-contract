import { network } from "hardhat";


async function main() {
    const { viem } = await network.connect({
      network: "localhost",
      chainType: "op",
    });
    
  console.log("Sending transaction using the OP chain type");

    // Lấy public client và wallet clients
  const publicClient = await viem.getPublicClient();
  const [walletClient] = await viem.getWalletClients();

  console.log("Deployer:", walletClient.account.address);

   // ✅ deployContract nhận object config
  const bank = await viem.deployContract("Bank",[], {
        client: {
        wallet: walletClient,
    },
  });

  console.log("Bank deployed at:", bank.address);   

  //  // Gửi 0.001 ETH vào Bank
  // const depositTx = await bank.write.deposit({
  //   account: walletClient.account,
  //   value: 1_000_000_000_000_000n, // 0.001 ETH
  // });

  //  await publicClient.waitForTransactionReceipt({ hash: depositTx });
  // console.log("Deposit tx:", depositTx);

  // const balance = await bank.read.getBalance({
  //   account: wallet2.account,
  // });

  // console.log("Current balance:", balance.toString());
}


main().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});
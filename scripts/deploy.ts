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
}


main().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});
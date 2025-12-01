import { network } from "hardhat";

async function main() {
    // const {viem,bank} = await ConnectBank()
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

    console.log("Bank at:", bank.address);
    console.log("Wallet:", walletClient.account.address);

    const balance = await bank.read.getBalance({
        account: walletClient.account.address,
    });
    console.log("Current Bank balance:", balance.toString());

}

main().catch(console.error);

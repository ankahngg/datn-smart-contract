import { network } from "hardhat";

async function main() {
  const { viem } = await network.connect({
    network: "localhost",
    chainType: "op",
  });

  console.log("Sending transaction using the OP chain type");
  const publicClient = await viem.getPublicClient();
  const [walletClient, walletClient2] = await viem.getWalletClients();

    const bankNFT = await viem.getContractAt(
        "BankNFT",
        "0x5FbDB2315678afecb367f032d93F642f64180aa3"
    );
    console.log("Connect to bankNFT:", bankNFT.address);

    const bank = await viem.getContractAt(
        "Bank2",
        "0xDc64a140Aa3E981100a9becA4E685f962f0cF6C9"
    );
    console.log("Connect to Bank:", bank.address);

    const owner = await publicClient.readContract({
        address: bankNFT.address,
        abi: bankNFT.abi,
        functionName: "owner",
        args: [],
    });
    
    console.log("BankNFT owner :", owner);

    console.log("Public client account:", publicClient.account);

    const setBankInBankNFT = await walletClient.writeContract({
        address: "0x5FbDB2315678afecb367f032d93F642f64180aa3",
        abi: bankNFT.abi,
        functionName: "setBank",
        args: ["0xDc64a140Aa3E981100a9becA4E685f962f0cF6C9"],
        account: walletClient.account,
    });
    const receipt = await publicClient.waitForTransactionReceipt({ hash: setBankInBankNFT });
    if (receipt.status === "success") {
        console.log("Set Bank address in BankNFT succeeded");
    }
    else {
        console.log("Set Bank address in BankNFT transaction failed");
    }
}

main().catch(console.error);

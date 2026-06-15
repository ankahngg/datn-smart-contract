import { network } from "hardhat";

async function main() {
    // const {viem,bank} = await ConnectBank()
    const { viem } = await network.connect({
        network: "localhost",
        chainType: "op",
      });
      
    console.log("Sending transaction using the OP chain type");

    const publicClient = await viem.getPublicClient();
    const [walletClient] = await viem.getWalletClients();

    const mockUSDC = await viem.getContractAt(
        "MockUSDC",
        "0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512"
    );
    console.log("Connect to MockUSDC:", mockUSDC.address);

    // Mint USDC
    const mintUSDC = await walletClient.writeContract({
        address: "0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512",
        abi: mockUSDC.abi,
        functionName: "mint",
        args: ["0xdf3e18d64bc6a983f673ab319ccae4f1a57c7097", BigInt(10000 * 10 ** 6)], // mint 10000 USDC to the specified address
        account: publicClient.account,
    });

    // check mintUSDC transaction
    const receipt = await publicClient.waitForTransactionReceipt({ hash: mintUSDC });
    if (receipt.status === "success") {
        console.log("Mint USDC to 0xdf3e18d64bc6a983f673ab319ccae4f1a57c7097 succeeded");
    } else {
        console.log("Mint USDC to 0xdf3e18d64bc6a983f673ab319ccae4f1a57c7097 transaction failed");
    }

    // check the balance of the account after minting
    const balance = await mockUSDC.read.balanceOf(["0xdf3e18d64bc6a983f673ab319ccae4f1a57c7097"]);
    console.log("New 0xdf3e18d64bc6a983f673ab319ccae4f1a57c7097 balance:", balance.toString());

    const mintUSDC2 = await walletClient.writeContract({
        address: "0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512",
        abi: mockUSDC.abi,
        functionName: "mint",
        args: ["0xf39fd6e51aad88f6f4ce6ab8827279cfffb92266", BigInt(10000 * 10 ** 6)], // mint 10000 USDC to the specified address
        account: publicClient.account,
    });

    // check mintUSDC2 transaction
    const receipt2 = await publicClient.waitForTransactionReceipt({ hash: mintUSDC2 });
    if (receipt2.status === "success") {
        console.log("Mint USDC to 0xf39fd6e51aad88f6f4ce6ab8827279cfffb92266 succeeded");
    }
    else {
        console.log("Mint USDC to 0xf39fd6e51aad88f6f4ce6ab8827279cfffb92266 transaction failed");
    }
    // check the balance of the account after minting
    const balance2 = await mockUSDC.read.balanceOf(["0xf39fd6e51aad88f6f4ce6ab8827279cfffb92266"]);
    console.log("New 0xf39fd6e51aad88f6f4ce6ab8827279cfffb92266 balance:", balance2.toString());

    

    const mintUSDC3 = await walletClient.writeContract({
        address: "0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512",
        abi: mockUSDC.abi,
        functionName: "mint",
        args: ["0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC", BigInt(10000 * 10 ** 6)], // mint 10000 USDC to the specified address
        account: publicClient.account,
    });

    // check mintUSDC2 transaction
    const receipt3 = await publicClient.waitForTransactionReceipt({ hash: mintUSDC3 });
    if (receipt3.status === "success") {
        console.log("Mint USDC to 0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC succeeded");
    }
    else {
        console.log("Mint USDC to 0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC transaction failed");
    }
    // check the balance of the account after minting
    const balance3 = await mockUSDC.read.balanceOf(["0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC"]);
    console.log("New 0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC balance:", balance3.toString());

}

main().catch(console.error);

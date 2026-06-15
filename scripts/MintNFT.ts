import { network } from "hardhat";

async function main() {
  const { viem } = await network.connect({
    network: "localhost",
    chainType: "op",
  });

  console.log("Sending transaction using the OP chain type");
  const publicClient = await viem.getPublicClient();
  const [walletClient, walletClient2] = await viem.getWalletClients();

    const mockNFT = await viem.getContractAt(
        "MockNFT",
        "0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512"
    );
    console.log("Connect to MockNFT:", mockNFT.address);

    // Mint NFT
    const mintNFT = await walletClient.writeContract({
        address: "0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512",
        abi: mockNFT.abi,
        functionName: "mint",
        args: ["0xdf3e18d64bc6a983f673ab319ccae4f1a57c7097", "ipfs://example-metadata.json"],
        account: publicClient.account,
    });

    // check mintNFT transaction
    const receipt = await publicClient.waitForTransactionReceipt({ hash: mintNFT });

    if (receipt.status === "success") {
        console.log("Mint NFT to 0xdf3e18d64bc6a983f673ab319ccae4f1a57c7097 succeeded");
    }
    else {
        console.log("Mint NFT to 0xdf3e18d64bc6a983f673ab319ccae4f1a57c7097 transaction failed");
    }
    
    const mintNFT2 = await walletClient2.writeContract({
        address: "0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512",
        abi: mockNFT.abi,
        functionName: "mint",
        args: ["0xf39fd6e51aad88f6f4ce6ab8827279cfffb92266", "ipfs://example-metadata2.json"],
        account: publicClient.account,
    });

    // check mintNFT2 transaction
    const receipt2 = await publicClient.waitForTransactionReceipt({ hash: mintNFT2 });
    if (receipt2.status === "success") {
        console.log("Mint NFT to 0xf39fd6e51aad88f6f4ce6ab8827279cfffb92266 succeeded");
    }
    else {
        console.log("Mint NFT to 0xf39fd6e51aad88f6f4ce6ab8827279cfffb92266 transaction failed");
    }

    // check the owner of the minted NFTs
    const owner1 = await mockNFT.read.ownerOf([BigInt(0)]);
    console.log("Owner of NFT 0:", owner1);
    const owner2 = await mockNFT.read.ownerOf([BigInt(1)]);
    console.log("Owner of NFT 1:", owner2);
}

main().catch(console.error);

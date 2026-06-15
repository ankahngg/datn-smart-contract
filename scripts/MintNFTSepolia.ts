import { network } from "hardhat";

async function main() {
  const { viem } = await network.connect({
    network: "sepolia",
  });

  const [walletClient] = await viem.getWalletClients();
  const publicClient = await viem.getPublicClient();

  const nftAddress = "0xE7fC53AB9634aA4005fd6Ac26fE46570Bf112023";

  const mockNFT = await viem.getContractAt("MockNFT", nftAddress);
  console.log("Connect to MockNFT:", mockNFT.address);

  // Mint NFT
  const mintNFT = await walletClient.writeContract({
    address: nftAddress,
    abi: mockNFT.abi,
    functionName: "mint",
    args: [
      "0xD838d5d1B7d03544BF95Aaa8FC5B0EF3a4088a95",
      "ipfs://bafybeiflv46wojuufd4azbortn3nndygudkk275fm6ltccclgf25xyg6pu"
    ],
    account: walletClient.account,
  });

  // check mintNFT transaction
  const receipt = await publicClient.waitForTransactionReceipt({
    hash: mintNFT,
  });

  if (receipt.status === "success") {
    console.log("Mint succeeded");
  } else {
    console.log("Mint failed");
  }
}

main().catch(console.error);

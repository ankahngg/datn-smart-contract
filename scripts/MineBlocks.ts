import { network } from "hardhat";

async function mineBlocks(numBlocks: number) {
  const { viem } = await network.connect({
    network: "localhost",
    chainType: "op",
  });

  console.log("Sending transaction using the OP chain type");
  const publicClient = await viem.getPublicClient();
  const [walletClient, walletClient2] = await viem.getWalletClients();
    console.log(`⛏️ Mining ${numBlocks} blocks...`);

    const hexBlocks = "0x" + numBlocks.toString(16);

     await publicClient.request({
    method: "hardhat_mine",
    params: [hexBlocks],
  });

   const blockNumber = await publicClient.getBlockNumber();

    console.log(`✅ Done. Current block: ${blockNumber}`);
}

async function main() {
  const numBlocks = parseInt(process.env.NUM_BLOCKS || "");

  if (isNaN(numBlocks)) {
    console.error("❌ Please set NUM_BLOCKS");
    process.exit(1);
  }

  await mineBlocks(numBlocks);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
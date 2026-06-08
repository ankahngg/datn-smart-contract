import hre, { network } from "hardhat";

async function main() {
    // const {viem,bank} = await ConnectBank()
    const { viem, networkHelpers } = await hre.network.connect({
        network: "localhost",
        chainType: "op",
    });
      
    // Fast forward time by 10 months (300 days)
    const secondsInMonth = 30 * 24 * 60 * 60 * 10;
    await networkHelpers.time.increase(secondsInMonth);
    console.log(`Fast forwarded time by ${secondsInMonth} seconds (1 month).`);

    // Check the current block timestamp
    const publicClient = await viem.getPublicClient();
    const latestBlock = await publicClient.getBlock();
    console.log(`New block timestamp: ${latestBlock.timestamp} (Unix time)`);
}

main().catch(console.error);

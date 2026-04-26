import { network } from "hardhat";

async function main() {
  const { viem } = await network.connect({
    network: "localhost",
    chainType: "op",
  });

  console.log("Sending transaction using the OP chain type");

    const mockNFT = await viem.getContractAt(
        "MockNFT",
        "0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512"
    );
    console.log("Connect to MockNFT:", mockNFT.address);


    // check the owner of the minted NFTs
    const owner1 = await mockNFT.read.ownerOf([BigInt(0)]);
    console.log("Owner of NFT 0:", owner1);
    const owner2 = await mockNFT.read.ownerOf([BigInt(1)]);
    console.log("Owner of NFT 1:", owner2);
}

main().catch(console.error);

import { network } from "hardhat";

async function ConnectNetwork() {
    const { viem } = await network.connect({
        network: "hardhatOp",
        chainType: "op",
      });
    
      console.log("Sending transaction using the OP chain type");
    return viem;
}

export default ConnectNetwork;
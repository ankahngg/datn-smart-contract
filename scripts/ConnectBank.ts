import { network } from "hardhat";

async  function ConnectBank() {
    const { viem } = await network.connect({
        network: "hardhatOp",
        chainType: "op",
      });
      
    console.log("Sending transaction using the OP chain type");

    const bank = await viem.getContractAt(
        "Bank",
        "0x5FbDB2315678afecb367f032d93F642f64180aa3"
    );
    console.log("Connect to bank");

    return {viem,bank}
     
}

export default ConnectBank;
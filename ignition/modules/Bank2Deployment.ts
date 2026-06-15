import { buildModule } from "@nomicfoundation/hardhat-ignition/modules";
import USDCModule from "./MockUSDCDeployment.js";
import BankNFTModule from "./BankNFT.js";
const Bank2Module = buildModule("BankModule", (m) => {
    const {bankNFT} = m.useModule(BankNFTModule);
    // const usdc = "0x1c7D4B196Cb0C7B01d743Fbc6116a902379C7238";
    const {usdc} = m.useModule(USDCModule);

    const bank = m.contract("Bank2", [usdc,bankNFT]);
    
    return { bank };
});

export default Bank2Module;

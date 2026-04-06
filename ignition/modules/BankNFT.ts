import { buildModule } from "@nomicfoundation/hardhat-ignition/modules";

const BankNFTModule = buildModule("BankNFTModule", (m) => {
  // deploy Bank contract
  
  const bankNFT = m.contract("BankNFT");

  return { bankNFT };
});

export default BankNFTModule;

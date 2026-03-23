import { buildModule } from "@nomicfoundation/hardhat-ignition/modules";

const MockNFTModule = buildModule("MockNFTModule", (m) => {
  // deploy Bank contract
  
  const mockNFT = m.contract("MockNFT");

  return { mockNFT };
});

export default MockNFTModule;

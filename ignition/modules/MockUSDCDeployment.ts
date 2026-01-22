import { buildModule } from "@nomicfoundation/hardhat-ignition/modules";

const USDCModule = buildModule("USDCModule", (m) => {
  // deploy Bank contract
  
  const usdc = m.contract("MockUSDC");

  return { usdc };
});

export default USDCModule;

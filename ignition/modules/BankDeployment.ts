import { buildModule } from "@nomicfoundation/hardhat-ignition/modules";
import MockOracleDeployer from "./MockOracleDeployer.js";
import USDCModule from "./MockUSDCDeployment.js";
import dotenv from "dotenv";
const BankModule = buildModule("BankModule", (m) => {
  // deploy Bank contract

  // USDC address
  // 0x5FbDB2315678afecb367f032d93F642f64180aa3 - address test
  // 0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512 - address local hardhat
  // 0xB7DC5337595AB552519fCd65E97fA19DD30b4e41; Địa chỉ hợp đồng USDC trên mạng Sepolia

  // Chainlink ETH/USD Sepolia Price Feed address

  // Bank address in Sepolia
  // 0xE9DCB4B055e33b295F0D879A70828c08344C330F
  // 0xbE03f9B13447E8f61ec54217B60358a554B8Da0e
  // 0x196046C025db8FcA5B9B8C692aB693aAf2a68e9f
  // 0x24e67e176BDb0865FCeB19d7B27B8301336edb9a

  dotenv.config();

  if (!process.env.DEV_MODE || process.env.DEV_MODE === "true") {
    console.log("Running in development mode. Deploying to local network...");
    
      const {oracle} = m.useModule(MockOracleDeployer);
      const {usdc} = m.useModule(USDCModule);

      const bank = m.contract("Bank", [oracle,usdc]);
    
      return { bank };
  }
  else {
    console.log("Running in production mode. Deploying to Sepolia...");
    const usdc = "0xB7DC5337595AB552519fCd65E97fA19DD30b4e41"
    const oracle = "0x694AA1769357215DE4FAC081bf1f309aDC325306"

    const bank = m.contract("Bank", [oracle,usdc]);
    
    return { bank };
  }
});

export default BankModule;

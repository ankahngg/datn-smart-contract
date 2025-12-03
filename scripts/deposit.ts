import { network } from "hardhat";


async function mintUSDC(usdc : any,to: `0x${string}`, amount: bigint) { {
  return await usdc.write.mint([to, amount]);
}

async function setUp() {
  console.log("Init blockchain network");
  const { viem } = await network.connect({
    network: "localhost",
    chainType: "op",
  });

  console.log("Set up wallets and clients");
  const publicClient = await viem.getPublicClient();
  const [walletClient, walletClient2, walletClient3] = await viem.getWalletClients();
  
  console.log("Deploying MockUSDC contract...");
  const usdc = await viem.deployContract("MockUSDC");
  console.log("MockUSDC deployed at:", usdc.address);

  console.log("Deploying bank contract...");
  const bank = await viem.deployContract("Bank");
  console.log("Bank deployed at:", bank.address);
  console.log("Wallet:", walletClient.account.address);
  
  // Cấp một số USDC giả cho wallet1
  const mintTx = await mintUSDC(usdc, walletClient.account.address, 1_000_000_000_000n); // 1000 USDC (6 chữ số thập phân)
  await publicClient.waitForTransactionReceipt({ hash: mintTx });
  console.log("Minted 1000 USDC to wallet1:", walletClient.account.address);

  // Cấp một số USDC giả cho wallet2
  const mintTx2 = await mintUSDC(usdc, walletClient2.account.address, 500_000_000_000n); // 500 USDC (6 chữ số thập phân)
  await publicClient.waitForTransactionReceipt({ hash: mintTx2 });
  console.log("Minted 500 USDC to wallet2:", walletClient2.account.address);

  

}

async function main() {


 

  const depositTx = await bank.write.depositEther({
    account: walletClient.account,
    value: 1_000_000_000_000_000n, // 0.001 ETH
  });

  await publicClient.waitForTransactionReceipt({ hash: depositTx });
  console.log("Deposit tx:", depositTx);
  
  const balance = await bank.read.balancesETH([walletClient.account.address]);
  console.log("Balance after deposit:", balance);
}

main().catch(console.error);

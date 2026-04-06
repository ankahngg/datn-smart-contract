import { network } from "hardhat";

async function main() {
	const { viem } = await network.connect({
		network: "localhost",
		chainType: "op",
	});

	console.log("Sending transaction using the OP chain type");

	const bank = await viem.getContractAt(
		"Bank2",
		"0xDc64a140Aa3E981100a9becA4E685f962f0cF6C9"
	);
	console.log("Connected to Bank:", bank.address);

	const publicClient = await viem.getPublicClient();
	const [walletClient] = await viem.getWalletClients();

	// Amount of ETH to deposit (in wei) – here: 1 ETH
	const depositAmount = 1_000000000000000000n;

	const txHash = await bank.write.depositEther({
		account: walletClient.account,
		value: depositAmount,
	});

	const receipt = await publicClient.waitForTransactionReceipt({ hash: txHash });

	console.log("Deposit tx hash:", txHash);
	console.log("Status:", receipt.status);
	console.log("Deposited", depositAmount.toString(), "wei to Bank");
	console.log("Wallet:", walletClient.account.address);
}

main().catch(console.error);


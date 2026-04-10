import { network } from "hardhat";

async function main() {
  const connection = await network.connect();
  const ethers = connection.ethers;

  // 1. Setup actors
  const userPrivateKey = "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80";
  const user = new ethers.Wallet(userPrivateKey);
  const signers = await ethers.getSigners();
  const relayer = signers[0]; // Relayer pays the gas

  // PASTE DEPLOYED ADDRESSES HERE
  const forwarderAddress = "0xC8c76A6852CC50E013c904937Ef26fe5353f2b61";
  const targetAddress = "0xce8660C1fc9A7BAa3261958cBa45BA34feaE9863";

  console.log(`User Address:    ${user.address}`);
  console.log(`Relayer Address: ${relayer.address}\n`);

  const targetInterface = new ethers.Interface(["function inc()", "function x() view returns (uint)"]);
  const functionData = targetInterface.encodeFunctionData("inc");

  const forwarderAbi = [
    "function nonces(address) view returns (uint256)",
    "function executeBatchMetaTransaction((address target, bytes data, uint256 nonce, uint256 deadline) req, bytes signature) external returns (bool)"
  ];
  const forwarderContract = new ethers.Contract(forwarderAddress, forwarderAbi, relayer);

  // ---------------------------------------------------------
  // 2. CREATE THE BATCHED PAYLOAD
  // ---------------------------------------------------------
  // We want to hit the same Counter contract 3 times
  const targetsArray = [targetAddress, targetAddress, targetAddress];
  const callsArray = [functionData, functionData, functionData];

  // Pack the arrays into a single 'bytes' string using the ABI Coder
  const batchedPayload = ethers.AbiCoder.defaultAbiCoder().encode(
      ["address[]", "bytes[]"],
      [targetsArray, callsArray]
  );

  // ---------------------------------------------------------
  // 3. EIP-712 SIGNING (Off-Chain)
  // ---------------------------------------------------------
  const currentNonce = await forwarderContract.nonces(user.address);
  const deadline = Math.floor(Date.now() / 1000) + 3600;

  const domain = {
    name: "MinimalForwarder",
    version: "1",
    chainId: (await ethers.provider.getNetwork()).chainId,
    verifyingContract: forwarderAddress
  };
  console.log("Domain for EIP-712:", domain);

  const types = {
    ForwardRequest: [
      { name: "target", type: "address" },
      { name: "data", type: "bytes" },
      { name: "nonce", type: "uint256" },
      { name: "deadline", type: "uint256" }
    ]
  };
  console.log("Types for EIP-712:", types);

  const message = {
    target: forwarderAddress, // In a batch, the target of the top-level payload is the Forwarder itself
    data: batchedPayload,
    nonce: currentNonce,
    deadline: deadline
  };

  console.log(`User signing batched payload (Nonce: ${currentNonce})...`);
  const signature = await user.signTypedData(domain, types, message);
  console.log("Signature:", signature);

  // ---------------------------------------------------------
  // 4. ON-CHAIN EXECUTION
  // ---------------------------------------------------------
  console.log("Relayer submitting batched transaction...");

  const tx = await forwarderContract.executeBatchMetaTransaction(
    message,
    signature
  );

  const receipt = await tx.wait();
  console.log(`✅ Transaction sent successfully! Gas used: ${receipt?.gasUsed}`);

  // ---------------------------------------------------------
  // 5. VERIFICATION
  // ---------------------------------------------------------
  const counterContract = new ethers.Contract(targetAddress, targetInterface, ethers.provider);
  const currentX = await counterContract.x();
  console.log(`\nSuccess! Counter 'x' jumped by 3. It is now: ${currentX.toString()}`);
}

main().catch(console.error);

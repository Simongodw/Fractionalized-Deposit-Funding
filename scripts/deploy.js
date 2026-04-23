const { ethers } = require("hardhat");

async function main() {
    console.log("Deploying LeaseAgreement contract...");

    const LeaseAgreement = await ethers.getContractFactory("LeaseAgreement");
    const leaseAgreement = await LeaseAgreement.deploy();

    await leaseAgreement.waitForDeployment();

    const contractAddress = await leaseAgreement.getAddress();
    console.log("LeaseAgreement deployed to:", contractAddress);

    // Example: Initialize a test lease with 5 co-signers
    console.log("\nInitializing example lease...");
    
    const [owner, lessor, lessee, funder1, funder2, funder3, funder4, funder5] = await ethers.getSigners();
    
    const TOTAL_DEPOSIT = ethers.parseEther("10"); // 10 ETH
    const LEASE_DURATION = 365 * 24 * 60 * 60; // 1 year
    
    const funderPubkeys = [
        funder1.address,
        funder2.address, 
        funder3.address,
        funder4.address,
        funder5.address
    ];
    
    const funderAmounts = [
        ethers.parseEther("2"),    // funder1: 2 ETH (20%)
        ethers.parseEther("1.5"),  // funder2: 1.5 ETH (15%)
        ethers.parseEther("3"),    // funder3: 3 ETH (30%)
        ethers.parseEther("2.5"),  // funder4: 2.5 ETH (25%)
        ethers.parseEther("1")     // funder5: 1 ETH (10%)
    ];

    const initTx = await leaseAgreement.initializeLease(
        lessee.address,
        lessor.address,
        TOTAL_DEPOSIT,
        LEASE_DURATION,
        funderPubkeys,
        funderAmounts
    );

    const receipt = await initTx.wait();
    const leaseId = 0; // First lease will have ID 0

    console.log("Example lease initialized with ID:", leaseId);
    console.log("Total deposit required:", ethers.formatEther(TOTAL_DEPOSIT), "ETH");
    console.log("Funding deadline:", (await leaseAgreement.getLeaseInfo(leaseId)).fundingDeadline);
    
    console.log("\nFunder breakdown:");
    for (let i = 0; i < funderPubkeys.length; i++) {
        const funderInfo = await leaseAgreement.getFunderInfo(leaseId, funderPubkeys[i]);
        console.log(`  Funder ${i+1}: ${funderPubkeys[i]}`);
        console.log(`    Target: ${ethers.formatEther(funderInfo.targetAmount)} ETH`);
        console.log(`    Percentage: ${funderInfo.contributionPercentage.toNumber() / 100}%`);
    }

    console.log("\nDeployment complete!");
    console.log("You can now test the contract by having funders call contributeDeposit() with their target amounts.");
}

main()
    .then(() => process.exit(0))
    .catch((error) => {
        console.error(error);
        process.exit(1);
    });

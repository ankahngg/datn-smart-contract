// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";
import "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "./BankNFT.sol";

contract Bank2 is IERC721Receiver, ReentrancyGuard {
    using SafeERC20 for IERC20;

    // Lưu trữ số dư USDC (Coin tự phát hành) của mỗi người dùng
    mapping(address => uint) public balancesUSDC;

    // Lưu trữ số dư ETH (Sử dụng làm thế chấp) của mỗi người dùng
    mapping(address => uint) public balancesETH;

    enum CollateralType {
        ETH,
        NFT
    }

    enum LoanStatus {
        ACTIVE,
        PAID,
        AUCTION,
        LIQUIDATED
    }

    enum ApplicationStatus {
        ACTIVE,
        ACCEPTED,
        CANCELLED
    }

    enum NFTStatus {
        ACTIVE,
        LOCKED,
        WITHDRAWN
    }

    // Hồ sơ vay
    struct LoanApplication {
        uint id;
        address borrower;
        CollateralType collateralType;
        uint256 collateralAmount;
        uint256 nftId;
        uint256 createdAt;
        uint256 acceptedOfferId;
        ApplicationStatus status;
    }

    struct LoanOffer {
        uint id;
        uint applicationId;
        address requester;
        uint256 loanAmount;
        uint256 interestRate; // in percentage by month
        uint256 duration; // in months
        uint256 totalAmountHaveToPay;
        uint256 createdAt;
        ApplicationStatus status;
    }

    // Lưu trữ các hồ sơ vay
    uint public loanApplicationIdCounter;
    mapping(uint => LoanApplication) public loanApplications;

    uint public loanOfferIdCounter;
    // Lưu trữ các đề nghị vay
    mapping(uint => LoanOffer) public loanOffers;

    struct Loan {
        uint id;
        address borrower;
        uint loanApplicationId;
        uint loanOfferId;
        uint startTime;
        uint amountHaveToPay;
        uint amountPaid;
        LoanStatus status;
    }

    uint public loanIdCounter;
    mapping(uint => Loan) public loans;

    struct Auction {
        uint id;
        uint loanId;
        address highestBidder;
        uint highestBid;
        uint startTime;
        bool isActive;
        uint endTime;
    }

    uint public auctionIdCounter;
    mapping(uint => Auction) public auctions;

    AggregatorV3Interface public priceFeed;
    BankNFT public bankNFT;
    IERC20 public usdcToken;
    address public owner;

    constructor(
        address priceFeedAddress,
        address usdcAddress,
        address bankNFTAddress
    ) {
        owner = msg.sender;
        // 0x5FbDB2315678afecb367f032d93F642f64180aa3 - address test
        // 0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512 - address local hardhat
        // 0xB7DC5337595AB552519fCd65E97fA19DD30b4e41; Địa chỉ hợp đồng USDC trên mạng Sepolia
        usdcToken = IERC20(usdcAddress); // Địa chỉ hợp đồng USDC trên mạng chính Ethereum
        priceFeed = AggregatorV3Interface(priceFeedAddress); // Chainlink ETH/USD Sepolia
        bankNFT = BankNFT(bankNFTAddress); // Địa chỉ hợp đồng BankNFT
    }

    event DepositUSDC(address indexed user, uint amount, uint timestamp);

    function depositUSDC(uint amount) external nonReentrant {
        require(amount > 0, "Invalid amount");
        uint beforeBalance = usdcToken.balanceOf(address(this));
        usdcToken.safeTransferFrom(msg.sender, address(this), amount);
        uint received = usdcToken.balanceOf(address(this)) - beforeBalance;
        balancesUSDC[msg.sender] += received;
        emit DepositUSDC(msg.sender, received, block.timestamp);
    }

    event WithdrawUSDC(address indexed user, uint amount, uint timestamp);

    function withdrawUSDC(uint amount) external nonReentrant {
        require(amount > 0, "Invalid amount");
        require(balancesUSDC[msg.sender] >= amount, "Not enough balance");
        balancesUSDC[msg.sender] -= amount;
        usdcToken.safeTransfer(msg.sender, amount);
        emit WithdrawUSDC(msg.sender, amount, block.timestamp);
    }

    event DepositEther(address indexed user, uint amount, uint timestamp);

    function depositEther() external payable {
        require(msg.value > 0, "Invalid amount");
        balancesETH[msg.sender] += msg.value;
        emit DepositEther(msg.sender, msg.value, block.timestamp);
    }

    event WithdrawEther(address indexed user, uint amount, uint timestamp);

    function withdrawEther(uint256 amount) external nonReentrant {
        require(amount > 0, "Invalid amount");
        require(balancesETH[msg.sender] >= amount, "Not enough balance");

        balancesETH[msg.sender] -= amount;

        (bool success, ) = payable(msg.sender).call{value: amount}("");
        require(success, "ETH transfer failed");

        emit WithdrawEther(msg.sender, amount, block.timestamp);
    }

    struct NFT {
        address owner;
        address nftAddress;
        uint256 tokenId;
        NFTStatus status;
    }

    uint public nftIdCounter;
    mapping(uint => NFT) public userNFTs; // Lưu trữ NFT
    mapping(bytes32 => bool) public pendingDeposits; // Lưu trữ các NFT đang trong quá trình gửi đến hợp đồng

    function depositNFT(address nftAddress, uint tokenId) external {
        // Hàm này cho phép người dùng gửi NFT vào làm tài sản thế chấp
        bytes32 key = keccak256(abi.encode(nftAddress, tokenId, msg.sender));

        pendingDeposits[key] = true;

        IERC721(nftAddress).safeTransferFrom(
            msg.sender,
            address(this),
            tokenId
        );
    }

    event DepositNFT(
        address owner,
        address indexed nftAddress,
        uint256 tokenId,
        uint nftId,
        NFTStatus status,
        uint timestamp
    );

    function onERC721Received(
        address /* operator */,
        address from,
        uint256 tokenId,
        bytes calldata /* data */
    ) external returns (bytes4) {
        bytes32 key = keccak256(abi.encode(msg.sender, tokenId, from));

        require(pendingDeposits[key], "Invalid deposit");

        delete pendingDeposits[key];

        nftIdCounter++;
        userNFTs[nftIdCounter] = NFT({
            owner: from,
            nftAddress: msg.sender,
            tokenId: tokenId,
            status: NFTStatus.ACTIVE
        });

        emit DepositNFT(
            from,
            msg.sender,
            tokenId,
            nftIdCounter,
            NFTStatus.ACTIVE,
            block.timestamp
        );

        return this.onERC721Received.selector;
    }

    event WithdrawNFT(
        address indexed user,
        uint256 nftId,
        address indexed nftAddress,
        uint256 tokenId,
        uint timestamp
    );

    function withdrawNFT(uint nftId) external nonReentrant {
        // Hàm này cho phép người dùng rút NFT đã gửi vào

        require(userNFTs[nftId].nftAddress != address(0), "NFT does not exist");
        require(
            userNFTs[nftId].owner == msg.sender,
            "You are not the owner of this NFT"
        );
        require(
            userNFTs[nftId].status == NFTStatus.ACTIVE,
            "Only NFT with ACTIVE status can be withdrawn"
        );

        IERC721(userNFTs[nftId].nftAddress).safeTransferFrom(
            address(this),
            msg.sender,
            userNFTs[nftId].tokenId
        );

        emit WithdrawNFT(
            msg.sender,
            nftId,
            userNFTs[nftId].nftAddress,
            userNFTs[nftId].tokenId,
            block.timestamp
        );

        delete userNFTs[nftId];
    }

    function getNFTCollateral(
        uint nftId
    ) external view returns (address, uint256, NFTStatus) {
        require(userNFTs[nftId].nftAddress != address(0), "NFT does not exist");
        // Chỉ trả về nếu NFT thuộc sở hữu của người gọi
        require(
            userNFTs[nftId].owner == msg.sender,
            "You are not the owner of this NFT"
        );
        return (
            userNFTs[nftId].nftAddress,
            userNFTs[nftId].tokenId,
            userNFTs[nftId].status
        );
    }

    function getBalanceUSDC() external view returns (uint) {
        return balancesUSDC[msg.sender];
    }

    function getBalanceETH() external view returns (uint) {
        return balancesETH[msg.sender];
    }

    function parseUSDC(uint amount) internal pure returns (uint) {
        return amount * 1e6;
    }

    function parseETH(uint amount) internal pure returns (uint) {
        return amount * 1e18;
    }

    function formatUSDC(uint amount) internal pure returns (uint) {
        return amount / 1e6;
    }

    function formatETH(uint amount) internal pure returns (uint) {
        return amount / 1e18;
    }

    event CollectFees(address indexed payer, uint amount, uint timestamp);

    function collectFees(address payer) internal {
        // Hàm này có thể được sử dụng để thu phí từ các giao dịch
        balancesUSDC[payer] -= parseUSDC(1); // Giả sử phí là 1 USDC
        balancesUSDC[owner] += parseUSDC(1);
        emit CollectFees(payer, 1, block.timestamp);
    }

    event CreateLoanApplication(
        uint indexed applicationId,
        address indexed borrower,
        CollateralType collateralType,
        uint collateralAmount,
        uint nftId,
        ApplicationStatus status,
        uint timestamp
    );
    event CreateLoanOffer(
        uint indexed offerId,
        uint indexed applicationId,
        address indexed lender,
        uint loanAmount,
        uint interestRate,
        uint duration,
        uint totalAmountHaveToPay,
        ApplicationStatus status,
        uint timestamp
    );

    function createLoanApplication(
        CollateralType collateralType,
        uint collateralAmount,
        uint nftId,
        uint loanAmount,
        uint interestRate,
        uint duration
    ) external {
        // Kiểm tra loại tài sản thế chấp và xác thực thông tin tương ứng
        if (collateralType == CollateralType.ETH) {
            // Nếu thế chấp là ETH, thì nftId sẽ bị bỏ qua
            require(
                collateralAmount > 0,
                "Collateral amount must be greater than 0"
            );
            require(
                balancesETH[msg.sender] >= collateralAmount,
                "Not enough ETH balance for collateral"
            );

            // Xử lý thế chấp ETH
            balancesETH[msg.sender] -= collateralAmount;
        } else if (collateralType == CollateralType.NFT) {
            // Nếu thế chấp là NFT, thì collateralAmount sẽ bị bỏ qua
            require(nftId > 0, "NFT ID must be provided for NFT collateral");
            require(
                userNFTs[nftId].nftAddress != address(0),
                "NFT does not exist"
            );
            require(
                userNFTs[nftId].owner == msg.sender,
                "You are not the owner of this NFT"
            );
            // Xử lý thế chấp NFT
            userNFTs[nftId].status = NFTStatus.LOCKED; // Đánh dấu NFT là đang bị khóa làm tài sản thế chấp
        } else {
            revert("Invalid collateral type");
        }

        uint256 totalOwed = loanAmount +
            ((loanAmount * interestRate * duration) / 100);

        // Tạo hồ sơ vay mới
        loanApplicationIdCounter++;
        loanApplications[loanApplicationIdCounter] = LoanApplication({
            id: loanApplicationIdCounter,
            borrower: msg.sender,
            collateralType: collateralType,
            collateralAmount: collateralAmount,
            nftId: nftId,
            createdAt: block.timestamp,
            acceptedOfferId: 0,
            status: ApplicationStatus.ACTIVE
        });

        // Tạo đề nghị vay mới dựa trên hồ sơ vay
        loanOfferIdCounter++;
        loanOffers[loanOfferIdCounter] = LoanOffer({
            id: loanOfferIdCounter,
            applicationId: loanApplicationIdCounter,
            requester: msg.sender, // offer là của chính người tạo hồ sơ vay
            loanAmount: loanAmount,
            interestRate: interestRate,
            duration: duration,
            totalAmountHaveToPay: totalOwed,
            createdAt: block.timestamp,
            status: ApplicationStatus.ACTIVE
        });

        emit CreateLoanApplication(
            loanApplicationIdCounter,
            msg.sender,
            collateralType,
            collateralAmount,
            nftId,
            ApplicationStatus.ACTIVE,
            block.timestamp
        );

        emit CreateLoanOffer(
            loanOfferIdCounter,
            loanApplicationIdCounter,
            msg.sender,
            loanAmount,
            interestRate,
            duration,
            totalOwed,
            ApplicationStatus.ACTIVE,
            block.timestamp
        );
    }

    event CancelLoanApplication(
        uint indexed applicationId,
        address indexed borrower,
        uint timestamp
    );

    function cancelLoanApplication(uint applicationId) external {
        LoanApplication storage application = loanApplications[applicationId];
        require(application.id != 0, "Application does not exist");
        require(
            application.borrower == msg.sender,
            "Only owner of this application can cancel this application"
        );
        require(
            application.status == ApplicationStatus.ACTIVE,
            "Only pending application can be cancelled"
        );

        // Trả lại tài sản thế chấp cho người tạo hồ sơ vay
        if (application.collateralType == CollateralType.ETH) {
            // Trả lại ETH thế chấp
            balancesETH[msg.sender] += application.collateralAmount;
        } else if (application.collateralType == CollateralType.NFT) {
            // Trả lại NFT thế chấp
            userNFTs[application.nftId].status = NFTStatus.ACTIVE; // Mở khóa NFT để có thể rút ra
        }

        // Đánh dấu hồ sơ vay là đã hủy
        application.status = ApplicationStatus.CANCELLED;
        emit CancelLoanApplication(applicationId, msg.sender, block.timestamp);
    }

    function createLoanOffer(
        uint applicationId,
        uint256 loanAmount,
        uint256 interestRate,
        uint256 duration
    ) external {
        require(
            loanApplications[applicationId].id != 0,
            "Application does not exist"
        );
        require(
            loanApplications[applicationId].status == ApplicationStatus.ACTIVE,
            "Only pending application can create offer"
        );

        if (loanApplications[applicationId].borrower != msg.sender) {
            // Nếu người tạo offer không phải người tạo hồ sơ vay thì khi offer sẽ phải ứng vào offer đó số tiền offer
            // => Người tạo offer phải có đủ số dư USDC để ứng trước cho khoản vay
            require(
                balancesUSDC[msg.sender] >= loanAmount,
                "Not enough USDC balance to create this offer"
            );
            // Trừ số dư USDC của người tạo offer để ứng trước cho khoản vay
            balancesUSDC[msg.sender] -= loanAmount;
        }

        uint256 totalOwed = loanAmount +
            ((loanAmount * interestRate * duration) / 100);

        // Tạo đề nghị vay mới dựa trên hồ sơ vay
        loanOfferIdCounter++;
        loanOffers[loanOfferIdCounter] = LoanOffer({
            id: loanOfferIdCounter,
            applicationId: applicationId,
            requester: msg.sender,
            loanAmount: loanAmount,
            interestRate: interestRate,
            duration: duration,
            totalAmountHaveToPay: totalOwed,
            createdAt: block.timestamp,
            status: ApplicationStatus.ACTIVE
        });

        emit CreateLoanOffer(
            loanOfferIdCounter,
            applicationId,
            msg.sender,
            loanAmount,
            interestRate,
            duration,
            totalOwed,
            ApplicationStatus.ACTIVE,
            block.timestamp
        );
    }

    event CancelLoanOffer(
        uint indexed offerId,
        address indexed lender,
        uint timestamp
    );

    function cancelLoanOffer(uint offerId) external {
        LoanOffer storage offer = loanOffers[offerId];
        require(offer.id != 0, "Offer does not exist");
        require(
            offer.requester == msg.sender,
            "Only owner of this offer can cancel this offer"
        );
        require(
            offer.status == ApplicationStatus.ACTIVE,
            "Only pending offer can be cancelled"
        );

        // Trả lại số dư USDC cho người tạo offer nếu sender không phải người tạo hồ sơ vay
        if (msg.sender != loanApplications[offer.applicationId].borrower)
            balancesUSDC[msg.sender] += offer.loanAmount;

        // Đánh dấu offer là đã xóa
        offer.status = ApplicationStatus.CANCELLED;
        emit CancelLoanOffer(offerId, msg.sender, block.timestamp);
    }

    event ApplyLoanApplication(
        uint offerId,
        uint applicationId,
        uint indexed loanId,
        address indexed borrower,
        address lender,
        uint256 loanAmount,
        uint amountHaveToPay,
        LoanStatus status,
        uint timestamp
    );

    function applyLoanApplication(uint offerId) external {
        LoanOffer storage offer = loanOffers[offerId];
        require(offer.id != 0, "Offer does not exist");
        require(
            offer.status == ApplicationStatus.ACTIVE,
            "Only active offer can be applied"
        );

        LoanApplication storage application = loanApplications[
            offer.applicationId
        ];
        require(
            application.status == ApplicationStatus.ACTIVE,
            "Only active application can be applied"
        );
        if (application.borrower == msg.sender) {
            // Nếu người apply là người tạo hồ sơ vay, thì có thể apply offer vay của người khác
            require(
                offer.requester != msg.sender,
                "You can only apply to offers created by other lenders"
            );

            // Tạo khoản vay mới
            loanIdCounter++;
            loans[loanIdCounter] = Loan({
                id: loanIdCounter,
                borrower: application.borrower,
                loanApplicationId: application.id,
                loanOfferId: offer.id,
                startTime: block.timestamp,
                amountHaveToPay: offer.totalAmountHaveToPay,
                amountPaid: 0,
                status: LoanStatus.ACTIVE
            });

            // Mint NFT đại diện cho khoản vay
            // NFT ID sẽ được gán bằng với loanId để dễ quản lý
            // Người cho vay là offer.lender
            bankNFT.mint(offer.requester, loanIdCounter);

            // Kích hoạt hồ sơ vay
            application.status = ApplicationStatus.ACCEPTED;

            // Chuyển tiền vay từ offer sang borrower
            // Vì người tạo offer đã bị trừ tiền khi tạo offer, nên ở đây chỉ cần cộng tiền cho borrower mà không cần trừ tiền của offer nữa
            balancesUSDC[application.borrower] += offer.loanAmount;
            // Delete offer sau khi đã được apply
            offer.status = ApplicationStatus.ACCEPTED;

            emit ApplyLoanApplication(
                offerId,
                application.id,
                loanIdCounter,
                application.borrower,
                offer.requester,
                offer.loanAmount,
                offer.totalAmountHaveToPay,
                LoanStatus.ACTIVE,
                block.timestamp
            );
        } else {
            // Nếu người apply không phải là người tạo hồ sơ vay, thì chỉ có thể apply offer vay của người tạo hồ sơ vay
            require(
                offer.requester == application.borrower,
                "You can only apply to offers created by the borrower"
            );
            require(
                offer.loanAmount <= balancesUSDC[msg.sender],
                "You are not enough USDC balance to apply this offer"
            );

            // Tinh toán số tiền phải trả (gốc + lãi)
            uint256 totalOwed = offer.loanAmount +
                ((offer.loanAmount * offer.interestRate * offer.duration) /
                    100);

            // Tạo khoản vay mới
            loanIdCounter++;
            loans[loanIdCounter] = Loan({
                id: loanIdCounter,
                borrower: application.borrower,
                loanApplicationId: application.id,
                loanOfferId: offer.id,
                startTime: block.timestamp,
                amountHaveToPay: totalOwed,
                amountPaid: 0,
                status: LoanStatus.ACTIVE
            });

            // Mint NFT đại diện cho khoản vay
            // NFT ID sẽ được gán bằng với loanId để dễ quản lý
            // Người cho vay là msg.sender
            bankNFT.mint(msg.sender, loanIdCounter);

            // Kích hoạt hồ sơ vay
            application.status = ApplicationStatus.ACCEPTED;
            offer.status = ApplicationStatus.ACCEPTED;

            // Chuyển tiền vay từ lender (người apply) sang borrower
            balancesUSDC[msg.sender] -= offer.loanAmount;
            balancesUSDC[application.borrower] += offer.loanAmount;

            emit ApplyLoanApplication(
                offerId,
                application.id,
                loanIdCounter,
                application.borrower,
                msg.sender,
                offer.loanAmount,
                totalOwed,
                LoanStatus.ACTIVE,
                block.timestamp
            );
        }
    }

    event PayLoan(
        uint indexed loanId,
        address indexed borrower,
        address indexed lender,
        uint256 amount,
        uint256 amountPaid,
        uint256 totalAmountHaveToPay,
        uint timestamp
    );

    function payLoan(uint loanId, uint amount) external {
        Loan storage loan = loans[loanId];
        require(loan.id != 0, "Loan does not exist");
        require(loan.status == LoanStatus.ACTIVE, "Loan is not active");
        require(loan.borrower == msg.sender, "Only borrower can pay this loan");
        require(amount > 0, "Invalid amount");
        require(
            balancesUSDC[msg.sender] >= amount,
            "Not enough USDC balance to pay this loan"
        );
        require(
            loan.amountPaid + amount <= loan.amountHaveToPay,
            "You are trying to pay more than you owe"
        );

        // Trừ số dư USDC của borrower
        balancesUSDC[msg.sender] -= amount;

        // Cộng số dư USDC cho lender
        address lender = bankNFT.ownerOf(loanId);
        balancesUSDC[lender] += amount;

        // Cập nhật số tiền đã trả cho khoản vay
        loan.amountPaid += amount;

        emit PayLoan(
            loanId,
            msg.sender,
            lender,
            amount,
            loan.amountPaid,
            loan.amountHaveToPay,
            block.timestamp
        );
    }

    event EndLoan(
        uint indexed loanId,
        address indexed borrower,
        address indexed lender,
        uint amountPaid,
        uint amountHaveToPay,
        uint remainingDebt,
        LoanStatus status,
        uint timestamp
    );

    function endLoan(uint loanId) external {
        Loan storage loan = loans[loanId];
        require(loan.id != 0, "Loan does not exist");
        require(loan.status == LoanStatus.ACTIVE, "Loan is not active");
        require(loan.borrower == msg.sender, "Only borrower can end this loan");
        uint remainingDebt = 0;
        if (loan.amountPaid < loan.amountHaveToPay) {
            // Nếu khoản vay chưa được trả đủ, thì thực hiện trả nợ còn thiếu
            remainingDebt = loan.amountHaveToPay - loan.amountPaid;
            require(
                balancesUSDC[msg.sender] >= remainingDebt,
                "Not enough USDC balance to pay the remaining debt"
            );
            // Trừ số dư USDC của borrower
            balancesUSDC[msg.sender] -= remainingDebt;

            // Cộng số dư USDC cho lender
            address lender = bankNFT.ownerOf(loanId);
            balancesUSDC[lender] += remainingDebt;

            // Cập nhật số tiền đã trả cho khoản vay
            loan.amountPaid += remainingDebt;
        }

        // Trả lại tài sản thế chấp cho borrower
        LoanApplication memory application = loanApplications[
            loan.loanApplicationId
        ];
        if (application.collateralType == CollateralType.ETH)
            // Trả lại ETH thế chấp
            balancesETH[msg.sender] += application.collateralAmount;
        else if (application.collateralType == CollateralType.NFT)
            // Trả lại NFT thế chấp
            userNFTs[application.nftId].status = NFTStatus.ACTIVE; // Mở khóa NFT để có thể rút ra

        // Đánh dấu khoản vay là đã thanh toán xong
        loan.status = LoanStatus.PAID;
        // Burn NFT đại diện cho khoản vay

        emit EndLoan(
            loanId,
            msg.sender,
            bankNFT.ownerOf(loanId),
            loan.amountPaid,
            loan.amountHaveToPay,
            remainingDebt,
            loan.status,
            block.timestamp
        );

        bankNFT.burn(loanId);
    }

    event StartAuction(
        uint indexed loanId,
        uint indexed auctionId,
        uint startPrice,
        uint startTime,
        uint endTime,
        uint timestamp
    );

    function startAuction(uint loanId) external {
        // Hàm này sẽ được gọi khi khoản vay quá hạn mà chưa được trả đủ
        // Cho phép mọi người có thể tham gia đấu giá tài sản thế chấp để thu hồi nợ

        require(loans[loanId].id != 0, "Loan does not exist");
        require(
            loans[loanId].status == LoanStatus.ACTIVE,
            "Loan is not active"
        );
        // Kiểm tra xem khoản vay đã quá hạn chưa (dựa trên startTime và duration của offer)
        Loan memory loan = loans[loanId];
        LoanOffer memory offer = loanOffers[loan.loanOfferId];
        require(
            block.timestamp > loan.startTime + offer.duration * 30 days,
            "Loan is not overdue yet"
        );

        uint remainingDebt = loan.amountHaveToPay - loan.amountPaid;
        uint collateralValue = offer.loanAmount;
        // start price = max(remainingDebt, collateralValue * 60%)
        uint startPrice = remainingDebt > (collateralValue * 60) / 100
            ? remainingDebt
            : (collateralValue * 60) / 100;

        // Tạo phiên đấu giá mới
        auctionIdCounter++;
        auctions[auctionIdCounter] = Auction({
            id: auctionIdCounter,
            loanId: loanId,
            highestBidder: address(0),
            highestBid: startPrice,
            startTime: block.timestamp,
            isActive: true,
            endTime: block.timestamp + 3 days // Phiên đấu giá kéo dài 3 ngày
        });

        // Đánh dấu khoản vay là đang đấu giá
        loans[loanId].status = LoanStatus.AUCTION;

        emit StartAuction(
            loanId,
            auctionIdCounter,
            startPrice,
            auctions[auctionIdCounter].startTime,
            auctions[auctionIdCounter].endTime,
            block.timestamp
        );
    }

    event Bid(
        uint indexed auctionId,
        address indexed bidder,
        uint bidAmount,
        uint endTime,
        uint timestamp
    );

    function bid(uint auctionId, uint bidAmount) external {
        // Hàm này cho phép mọi người tham gia đặt giá thầu để mua tài sản thế chấp của khoản vay đang trong trạng thái đấu giá

        Auction storage auction = auctions[auctionId];

        require(auction.id != 0, "Auction does not exist");
        require(auction.isActive == true, "Auction is not active");

        // Mỗi lần đặt giá phải cao hơn giá cao nhất hiện tại ít nhất 5%, nếu chưa có ai đặt giá thì giá đặt phải bằng giá khởi điểm
        uint minBid =  auction.highestBidder == address(0) ? auction.highestBid :
        auction.highestBid + (auction.highestBid * 5) / 100; 
        
        require(
            bidAmount >= minBid,
            "Bid amount must be at least 5% higher than current highest bid"
        );

        require(
            balancesUSDC[msg.sender] >= bidAmount,
            "Not enough USDC balance to place this bid"
        );

        // Nếu đã có người đặt giá trước đó, trả lại số tiền cho người đó
        if (auction.highestBidder != address(0)) {
            balancesUSDC[auction.highestBidder] += auction.highestBid;
        }

        // Trừ số dư USDC của người đặt giá hiện tại
        balancesUSDC[msg.sender] -= bidAmount;
        // Cập nhật người đặt giá cao nhất và số tiền đặt giá cao nhất
        auction.highestBidder = msg.sender;
        auction.highestBid = bidAmount;

        // Anti sniping: Nếu có người đặt giá mới trong vòng 10 phút cuối cùng của phiên đấu giá, thì thời gian kết thúc sẽ được kéo dài thêm 10 phút
        // Anti-sniping
        if (auction.endTime - block.timestamp < 10 minutes)
            auction.endTime += 10 minutes;

        emit Bid(
            auctionId,
            msg.sender,
            bidAmount,
            auction.endTime,
            block.timestamp
        );
    }

    event FinalizeAuction(
        uint indexed auctionId,
        address winner,
        uint winningBid,
        uint endTime,
        uint timestamp
    );

    function finalizeAuction(uint auctionId) external {
        // Hàm này sẽ được gọi sau khi phiên đấu giá kết thúc để xác định người chiến thắng và chuyển tài sản thế chấp cho người đó

        Auction storage auction = auctions[auctionId];

        require(auction.id != 0, "Auction does not exist");
        require(auction.isActive == true, "Auction is not active");
        require(
            block.timestamp >= auction.endTime,
            "Auction has not ended yet"
        );

        // Đánh dấu phiên đấu giá là đã kết thúc
        auction.isActive = false;

        Loan storage loan = loans[auction.loanId];
        LoanApplication memory application = loanApplications[
            loan.loanApplicationId
        ];
        NFT storage collateralNFT = userNFTs[application.nftId];

        // Lấy lender từ NFT đại diện cho khoản vay
        address lender = bankNFT.ownerOf(loan.id);

        if (auction.highestBidder != address(0)) {
            // Nếu có người đặt giá thì chuyển tài sản thế chấp cho người đó và trả tiền cho lender
            if (application.collateralType == CollateralType.ETH) {
                // Chuyển ETH thế chấp cho người chiến thắng
                balancesETH[auction.highestBidder] += application
                    .collateralAmount;
            } else if (application.collateralType == CollateralType.NFT) {
                // Chuyển NFT thế chấp cho người chiến thắng
                collateralNFT.owner = auction.highestBidder;
                collateralNFT.status = NFTStatus.ACTIVE; // Mở khóa NFT để người chiến thắng có thể rút ra
            }
            uint debt = loan.amountHaveToPay - loan.amountPaid;
            // Trả tiền nợ cho lender
            balancesUSDC[lender] += debt;
            // Trả lại phần tiền thừa (nếu có) cho người chiến thắng
            if (auction.highestBid > debt) {
                balancesUSDC[auction.highestBidder] += (auction.highestBid -
                    debt);
            }
        } else {
            // Nếu không có ai đặt giá, thì phải đưa tài sản thế chấp cho lender
            if (application.collateralType == CollateralType.ETH) {
                // Chuyển ETH thế chấp cho lender
                balancesETH[lender] += application.collateralAmount;
            } else if (application.collateralType == CollateralType.NFT) {
                // Chuyển NFT thế chấp cho lender
                collateralNFT.owner = lender;
                collateralNFT.status = NFTStatus.ACTIVE; // Mở khóa NFT để lender có thể rút ra
            }
        }

        // Đánh dấu khoản vay là đã thanh lý
        loan.status = LoanStatus.LIQUIDATED;

        emit FinalizeAuction(
            auctionId,
            auction.highestBidder,
            auction.highestBid,
            auction.endTime,
            block.timestamp
        );
    }

    struct LoanTransferApplication {
        uint id;
        uint loanId;
        address seller;
        uint price;
        uint256 createdAt;
        ApplicationStatus status;
    }

    struct LoanTransferOffer {
        uint id;
        uint applicationId;
        address buyer;
        uint price;
        uint256 createdAt;
        ApplicationStatus status;
    }

    uint public loanTransferApplicationIdCounter;
    mapping(uint => LoanTransferApplication) public loanTransferApplications;
    uint public loanTransferOfferIdCounter;
    mapping(uint => LoanTransferOffer) public loanTransferOffers;

    event CreateLoanTransferApplication(
        uint indexed applicationId,
        uint indexed loanId,
        address indexed seller,
        uint price,
        ApplicationStatus status,
        uint timestamp
    );

    function createLoanTransferApplication(uint loanId, uint price) external {
        // Hàm này cho phép người đang là lender của khoản vay tạo một hồ sơ bán khoản vay đó cho người khác với giá được định trước

        require(loans[loanId].id != 0, "Loan does not exist");
        require(
            loans[loanId].status == LoanStatus.ACTIVE,
            "Only active loan can be transferred"
        );
        address currentLender = bankNFT.ownerOf(loanId);
        // Kiểm tra xem sender có phải là lender hiện tại của khoản vay không
        require(
            currentLender == msg.sender,
            "Only current lender can create transfer application for this loan"
        );

        require(price > 0, "Invalid price");

        require(
            bankNFT.getApproved(loanId) == address(this),
            "You must approve the transfer of the loan NFT to the contract before creating transfer application"
        );

        loanTransferApplicationIdCounter++;
        loanTransferApplications[
            loanTransferApplicationIdCounter
        ] = LoanTransferApplication({
            id: loanTransferApplicationIdCounter,
            loanId: loanId,
            seller: currentLender,
            price: price,
            createdAt: block.timestamp,
            status: ApplicationStatus.ACTIVE
        });

        emit CreateLoanTransferApplication(
            loanTransferApplicationIdCounter,
            loanId,
            currentLender,
            price,
            ApplicationStatus.ACTIVE,
            block.timestamp
        );
    }

    event AcceptLoanTransferApplication(
        uint indexed applicationId,
        uint indexed loanId,
        address indexed buyer,
        address seller,
        uint offerId,
        uint price,
        ApplicationStatus status,
        uint timestamp
    );

    event CreateLoanTransferOffer(
        uint indexed offerId,
        uint indexed transferId,
        address indexed buyer,
        uint price,
        ApplicationStatus status,
        uint timestamp
    );

    function createLoanTransferOffer(uint applicationId, uint price) external {
        // Hàm này cho phép người khác tạo một offer giá để mua khoản vay đang được rao bán

        LoanTransferApplication storage application = loanTransferApplications[
            applicationId
        ];
        require(application.id != 0, "Application does not exist");
        require(
            application.status == ApplicationStatus.ACTIVE,
            "Only pending application can create transfer offer"
        );

        require(
            msg.sender != application.seller,
            "Seller cannot create transfer offer for his own transfer application, please use function updateLoanTransferApplication"
        );

        // Người tạo offer phải có đủ số dư USDC để trả tiền cho người bán nếu offer của họ được chấp nhận
        require(
            balancesUSDC[msg.sender] >= price,
            "Not enough USDC balance to create transfer offer for this loan transfer application"
        );

        // Trừ số dư USDC của người tạo offer để ứng trước cho việc mua khoản vay
        balancesUSDC[msg.sender] -= price;

        // Tạo offer mới cho hồ sơ bán khoản vay
        loanTransferOfferIdCounter++;
        loanTransferOffers[loanTransferOfferIdCounter] = LoanTransferOffer({
            id: loanTransferOfferIdCounter,
            applicationId: applicationId,
            buyer: msg.sender,
            price: price,
            createdAt: block.timestamp,
            status: ApplicationStatus.ACTIVE
        });

        emit CreateLoanTransferOffer(
            loanTransferOfferIdCounter,
            applicationId,
            msg.sender,
            price,
            ApplicationStatus.ACTIVE,
            block.timestamp
        );
    }

    event UpdateLoanTransferApplication(
        uint indexed applicationId,
        uint newPrice,
        uint timestamp
    );

    function updateLoanTransferApplication(
        uint applicationId,
        uint newPrice
    ) external {
        // Hàm này cho phép người tạo hồ sơ bán cập nhật giá bán của hồ sơ đó nếu chưa có ai chấp nhận

        LoanTransferApplication storage application = loanTransferApplications[
            applicationId
        ];
        require(application.id != 0, "Application does not exist");
        require(
            application.status == ApplicationStatus.ACTIVE,
            "Only pending application can be updated"
        );
        require(
            application.seller == msg.sender,
            "Only seller can update this transfer application"
        );

        application.price = newPrice;

        emit UpdateLoanTransferApplication(
            applicationId,
            newPrice,
            block.timestamp
        );
    }

    function acceptLoanTransferApplication(
        uint applicationId,
        uint offerId
    ) external {
        // Hàm này cho phép người khác hoặc chủ khoản vay chấp nhận offer hồ sơ bán khoản vay để trở thành lender mới của khoản vay đó

        // Nếu offerId = 0 thì người gọi hàm này phải không là người tạo hồ sơ bán và sẽ chấp nhận với giá được định trong hồ sơ bán
        if (offerId == 0) {
            LoanTransferApplication
                storage application = loanTransferApplications[applicationId];
            require(application.id != 0, "Application does not exist");
            require(
                msg.sender != application.seller,
                "Sender must not be the seller"
            );
            require(
                application.status == ApplicationStatus.ACTIVE,
                "Only active application can be accepted"
            );

            Loan memory loan = loans[application.loanId];
            require (
                loan.status == LoanStatus.ACTIVE,
                "Only active loan can be transferred"
            );
            require(
                bankNFT.ownerOf(application.loanId) == application.seller,
                "Seller is not the current lender of this loan"
            );

            // Người chấp nhận hồ sơ bán phải có đủ số dư USDC để trả tiền cho người bán
            require(
                balancesUSDC[msg.sender] >= application.price,
                "Not enough USDC balance to accept this transfer application"
            );

            // Trừ số dư USDC của người chấp nhận hồ sơ bán
            balancesUSDC[msg.sender] -= application.price;
            // Cộng số dư USDC cho người bán
            balancesUSDC[application.seller] += application.price;

            // Chuyển quyền sở hữu NFT đại diện cho khoản vay sang người chấp nhận hồ sơ bán
            bankNFT.safeTransferFrom(
                application.seller,
                msg.sender,
                application.loanId
            );

            // Đánh dấu hồ sơ bán là đã được chấp nhận
            application.status = ApplicationStatus.ACCEPTED;

            emit AcceptLoanTransferApplication(
                applicationId,
                application.loanId,
                msg.sender,
                application.seller,
                offerId,
                application.price,
                ApplicationStatus.ACCEPTED,
                block.timestamp
            );

            return;
        } else {
            // Nếu offerId != 0 thì người gọi hàm này phải là người tạo hồ sơ bán và sẽ chấp nhận offer của người khác
            LoanTransferOffer memory offer = loanTransferOffers[offerId];
            require(offer.id != 0, "Offer does not exist");
            LoanTransferApplication
                storage application = loanTransferApplications[
                    offer.applicationId
                ];
            require(application.id != 0, "Application does not exist");
            require(
                msg.sender == application.seller,
                "Only seller can accept offer for this transfer application"
            );
            require(
                application.status == ApplicationStatus.ACTIVE,
                "Only active application can be accepted"
            );

            Loan memory loan = loans[application.loanId];
            require (
                loan.status == LoanStatus.ACTIVE,
                "Only active loan can be transferred"
            );
            require(
                bankNFT.ownerOf(application.loanId) == application.seller,
                "Seller is not the current lender of this loan"
            );

            // Cộng số dư USDC cho người bán
            balancesUSDC[msg.sender] += offer.price;

            // Không cần trừ số dư USDC của người chấp nhận offer ở đây vì khi tạo offer đã bị trừ tiền rồi
            // Chuyển quyền sở hữu NFT đại diện cho khoản vay sang người chấp nhận offer
            bankNFT.safeTransferFrom(
                application.seller,
                offer.buyer,
                application.loanId
            );

            // Đánh dấu hồ sơ bán là đã được chấp nhận
            application.status = ApplicationStatus.ACCEPTED;

            emit AcceptLoanTransferApplication(
                applicationId,
                application.loanId,
                offer.buyer,
                msg.sender,
                offerId,
                offer.price,
                ApplicationStatus.ACCEPTED,
                block.timestamp
            );
            return;
        }
    }

    event CancelLoanTransferApplication(
        uint indexed applicationId,
        address indexed seller,
        uint timestamp
    );

    function cancelLoanTransferApplication(uint applicationId) external {
        // Hàm này cho phép người tạo hồ sơ bán hủy hồ sơ đó nếu chưa có ai chấp nhận

        LoanTransferApplication storage application = loanTransferApplications[
            applicationId
        ];
        require(application.id != 0, "Application does not exist");
        require(
            application.status == ApplicationStatus.ACTIVE,
            "Only pending application can be cancelled"
        );
        require(
            application.seller == msg.sender,
            "Only seller can cancel this transfer application"
        );

        emit CancelLoanTransferApplication(
            applicationId,
            msg.sender,
            block.timestamp
        );

        delete loanTransferApplications[applicationId];
    }

    event CancelLoanTransferOffer(
        uint indexed offerId,
        address indexed buyer,
        uint timestamp
    );

    function cancelLoanTransferOffer(uint offerId) external {
        // Hàm này cho phép người tạo offer hủy offer đó nếu chưa bị chấp nhận

        LoanTransferOffer storage offer = loanTransferOffers[offerId];
        require(offer.id != 0, "Offer does not exist");
        require(
            offer.buyer == msg.sender,
            "Only buyer can cancel this transfer offer"
        );

        // Trả lại số dư USDC cho người tạo offer
        balancesUSDC[msg.sender] += offer.price;

        // Thay đổi status về CANCELLED
        offer.status = ApplicationStatus.CANCELLED;

        emit CancelLoanTransferOffer(offerId, msg.sender, block.timestamp);
    }
}

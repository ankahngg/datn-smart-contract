// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract Bank {
    // Lưu tỉ lệ chuyển đổi giữa UST và ETH
    uint public UST_TO_ETH_RATE = 1000; // 1 ETH = 1000 UST

    // Lưu tỉ lệ loan với giá trị tài sản thế chấp tối đa
    uint public MAX_LOAN_TO_COLLATERAL = 70; // 70%

    // Lưu ngưỡng thanh lý
    uint public LIQUIDATION_THRESHOLD = 85; // 90%



    // Lưu tỉ lệ chiết khấu khi thanh lý thế chấp
    uint public LIQUIDATION_DISCOUNT_RATE = 8; // 10%

    // Lưu tỉ lệ chiết khấu khi trả sớm
    uint public PREPAY_DISCOUNT_RATE = 20; // 20%

    // Lưu trữ số dư UST (Coin tự phát hành) của mỗi người dùng
    mapping(address => uint) public balancesUST;

    // Lưu trữ số dư ETH (Sử dụng làm thế chấp) của mỗi người dùng
    mapping(address => uint) public balancesETH;

    address public owner;
    constructor() {
        owner = msg.sender;
        loanApplications.push(); // Đẩy một phần tử rỗng để tránh id = 0
        loans.push(); // Đẩy một phần tử rỗng để tránh id = 0
    }

    // Lưu trữ thông tin người dùng
    mapping(address => User) public user;

    // Lưu trữ thông tin các đơn đăng ký vay
    LoanApplication[] public loanApplications;
    mapping(uint => uint) public loanApplicationsIndexMap; // map từ id đơn vay đến index trong mảng loanApplications

    // Lưu trữ thông tin các khoản vay của người dùng
    Loan[] public loans;
    mapping(uint => uint) public loansIndexMap; // map từ id khoản vay đến index trong mảng loans

    function depositUST() external payable {
        balancesUST[msg.sender] += msg.value;
    }

    function depositEther() external payable {
        balancesETH[msg.sender] += msg.value;
    }

    function withdrawUST(uint amount) external {
        require(balancesUST[msg.sender] >= amount, "Not enough balance");
        balancesUST[msg.sender] -= amount;
        // Chuyển UST (giả lập bằng ETH trong hợp đồng này) trở lại người dùng
        payable(msg.sender).transfer(amount);
    }

    function withdrawEther(uint amount) external {
        require(balancesETH[msg.sender] >= amount, "Not enough balance");
        balancesETH[msg.sender] -= amount;
        // Chuyển ETH trở lại người dùng
        payable(msg.sender).transfer(amount);
    }

    function getBalance() external view returns (uint) {
        return balances[msg.sender];
    }


    struct User {
        string name;
        address user_public_key;
    }

    // Loan Application Structure
    struct LoanApplication {
        unit id;
        address borrower_public_key;
        uint duration_in_months;
        uint interest_rate_per_month;
        uint credit_amount;
        uint eth_collateral_amount;
        string other_data;
    }

    struct Loan {
        uint id;
        address borrower_public_key;
        address lender_public_key;
        uint start_timestamp;
        uint duration_in_months;
        uint end_timestamp;
        uint interest_rate_per_month;
        uint credit_amount;
        uint eth_collateral_amount;
        string other_data;
        uint last_payment_timestamp;
        uint credit_left;
    }

    uint public application_counter = 0;

    uint public loan_counter = 0;

    function createLoanApplication(uint duration, uint interest_rate_per_month, uint credit_amount, uint eth_collateral_amount) {
        // kiểm tra duration ít nhất là 3 tháng
        require(duration >= 3, "Duration must be at least 3 months");

        // kiểm tra interest_rate > 0
        require(interest_rate > 0, "Interest rate must be greater than 0");

        // kiểm tra credit_amount lớn hơn 0
        require(credit_amount > 0, "Credit amount must be greater than 0");

        // kiểm tra credit_amount không vượt quá tỉ lệ LTV
        uint max_credit_amount = eth_collateral_amount * UST_TO_ETH_RATE * MAX_LOAN_TO_COLLATERAL / 100;
        require(credit_amount <= max_credit_amount, "Credit amount exceeds max");
        
        // Tạo đơn vay
        LoanApplication memory application;
        application.id = application_counter++;
        application.borrower_public_key = msg.sender;
        application.duration_in_months = duration;
        application.interest_rate_per_month = interest_rate_per_month;
        application.credit_amount = credit_amount;
        application.eth_collateral_amount = eth_collateral_amount;
        application.isOpen = true;
        loanApplications.push(application);
        loanApplicationsMap[application.id] = loanApplications.length - 1;

        // Trừ số dư ETH thế chấp
        balancesETH[msg.sender] -= eth_collateral_amount;

        // trừ chi phí tạo đơn vay (giả sử là 1 UST)
        balancesUST[msg.sender] -= 1; 
        balancesUST[owner] += 1;
    }

    function cancelLoanApplication(uint application_id) public {
        // Kiểm tra application_index hợp lệ
        require(application_index < loanApplications.length, "Invalid application index");

        uint application_index = loanApplicationsIndexMap[application_id];
        LoanApplication memory application = loanApplications[application_index];

        // Kiểm tra đơn vay còn mở
        require(application.isOpen == true, "Application is already closed");

        // Kiểm tra người hủy là borrower
        require(application.borrower_public_key == msg.sender, "Only borrower can cancel the application");


        // Hoàn trả số dư ETH thế chấp
        balancesETH[msg.sender] += application.eth_collateral_amount;

        // Xóa đơn vay
        deleteLoanApplication(application_id,application_index);
    }

    function deleteLoanApplication(uint apllication_id, uint application_index) internal {
        // Xóa đơn vay khỏi danh sách
        loanApplications[application_index] = loanApplications[loanApplications.length - 1];
        loanApplications.pop();

        // Xóa mapping application cũ
        delete loanApplicationsIndexMap[apllication_id];

        // Cập nhật mapping cho đơn vay bị đổi vị trí (nếu có)
        if(application_index < loanApplications.length) {
            LoanApplication memory moved_application = loanApplications[application_index];
            loanApplicationsIndexMap[moved_application.id] = application_index;
        }
    }

    function deleteLoan(uint loan_id, uint loan_index) internal {
        // Xóa khoản vay khỏi danh sách
        loans[loan_index] = loans[loans.length - 1];
        loans.pop();

        // Xóa mapping khoản vay cũ
        delete loansIndexMap[loan_id];

        // Cập nhật mapping cho khoản vay bị đổi vị trí (nếu có)
        if(loan_index < loans.length) {
            Loan memory moved_loan = loans[loan_index];
            loansIndexMap[moved_loan.id] = loan_index;
        }
    }

    function calInterest(uint principal, uint rate_per_month, uint time_in_seconds) internal pure returns (uint) {
        // Lãi suất 1s = lãi suất tháng / (30 days * 24 hours * 60 minutes * 60 seconds)
        uint interest = principal * rate_per_month /  2592000 * time_in_seconds;
        return interest;
    }

    function doTransferUST(address from, address to, uint amount) internal {
        require(balancesUST[from] >= amount, "Insufficient UST balance for transfer");
        balancesUST[from] -= amount;
        balancesUST[to] += amount;
    }


    function applyLoanApplication(uint application_id) public {
        // Lấy index đơn vay từ id
        uint application_index = loanApplicationsIndexMap[application_id];
        require(application_index != 0, "Loan application does not exist");

        LoanApplication memory application = loanApplications[application_index];

        // Kiểm tra người apply không phải là borrower
        require(application.borrower_public_key != msg.sender, "Borrower cannot apply to own application");

        // Kiểm tra lender có đủ số dư UST để cho vay
        require(balancesUST[msg.sender] >= application.credit_amount, "Insufficient UST balance to fund the loan");

        // Tạo khoản vay
        Loan memory newLoan = Loan({
            id: loan_counter++,
            borrower_public_key: application.borrower_public_key,
            lender_public_key: msg.sender,
            start_timestamp: block.timestamp,
            duration_in_months: application.duration_in_months,
            end_timestamp: block.timestamp + (application.duration_in_months * 30 days),
            interest_rate_per_month: application.interest_rate_per_month,
            credit_amount: application.credit_amount,
            eth_collateral_amount: application.eth_collateral_amount,
            other_data: application.other_data,
            last_payment_timestamp: block.timestamp,
            credit_left: application.credit_amount
        });

        // Ghi nhận khoản vay 
        loans.push(newLoan);
        loansIndexMap[newLoan.id] = loans.length - 1;

        // Chuyển tiền từ lender đến borrower
        doTransferUST(msg.sender, application.borrower_public_key, application.credit_amount);

        // Trừ chi phí apply đơn vay (giả sử là 1 UST)
        balancesUST[msg.sender] -= 1;
        balancesUST[owner] += 1;

        // Xóa đơn vay khỏi danh sách
        deleteLoanApplication(application_id, application_index);
    }

    function payLoan(uint loan_id, uint amount) public {
        // Kiểm tra loan_index hợp lệ
        uint loan_index = loansIndexMap[loan_id];
        require(loan_index != 0, "Invalid loan id");

        // Lấy khoản vay của borrower
        Loan memory loan = loans[loan_index];

        // Kiểm tra người trả nợ là borrower
        require(loan.borrower_public_key == msg.sender, "Only borrower can pay the loan");

        // Kiểm tra có đủ số dư UST để trả nợ
        require(balancesUST[msg.sender] >= amount, "You do not have Insufficient UST balance to pay the loan");
        
        // Kiểm tra thời gian vay chưa kết thúc
        uint now = block.timestamp;
        uint time_left = loan.end_timestamp - now;
        require(time_left > 0, "Loan duration has ended");

        // Tính gốc ngưỡng hiện tại
        unit credit_threshold = loan.credit_amount / loan.duration_in_months * (time_left / (30 days) + 1);

        // Tính lãi suất ước tính theo giây
        uint estimate_interest = calInterest(loan.credit_left, loan.interest_rate_per_month, now - loan.last_payment_timestamp);

        // Tính số tiền trả nợ sau khi trừ lãi suất
        uint pay_after_interest = amount - estimate_interest;

        // Kiểm tra số tiền trả nợ với gốc ngưỡng
        if(loan.credit_left - pay_after_interest >= credit_threshold) {
            /// Nếu trả nợ không vượt quá gốc ngưỡng thì chấp nhận
            // Cập nhật số dư nợ còn lại
            loan.credit_left -= pay_after_interest;

            // Cập nhật thời gian trả nợ cuối cùng
            loan.last_payment_timestamp = now;

            // Trừ số dư UST của borrower và cộng số dư UST cho lender
            doTransferUST(msg.sender, loan.lender_public_key, amount);
        } else {
            /// Nếu trả nợ vượt quá gốc ngưỡng thì chỉ chấp nhận trả đến gốc ngưỡng
            uint acceptable_payment = loan.credit_left - credit_threshold + estimate_interest;
           
            // Cập nhật số dư nợ còn lại
            loan.credit_left = credit_threshold;

            // Cập nhật thời gian trả nợ cuối cùng
            loan.last_payment_timestamp = now;

            // Trừ số dư UST của borrower và cộng số dư UST cho lender
            doTransferUST(msg.sender, loan.lender_public_key, acceptable_payment);
        }

        if(loan.credit_left == 0) {
           // Trả lại số dư ETH thế chấp
            balancesETH[loan.borrower_public_key] += loan.eth_collateral_amount;

            // Xóa khoản vay khỏi danh sách của borrower
            deleteLoan(loan.id, loan_index);
        }
    }

    
    function payToThreshold(uint loan_id) public {
        // Kiểm tra loan_index hợp lệ
        uint loan_index = loansIndexMap[loan_id];
        require(loan_index != 0, "Invalid loan id");

        // Lấy khoản vay của borrower
        Loan memory loan = loans[loan_index];

        unit now = block.timestamp;

        // Kiểm tra thời gian vay chưa kết thúc
        uint time_left = loan.end_timestamp - now;
        require(time_left > 0, "Loan duration has ended");

        // Tính gốc ngưỡng hiện tại
        unit credit_threshold = loan.credit_amount / loan.duration_in_months * (time_left / (30 days) + 1);

        // Tính lãi suất ước tính theo giây
        uint estimate_interest = calInterest(loan.credit_left, loan.interest_rate_per_month, now - loan.last_payment_timestamp);

        // Tính số tiền cần trả để về ngưỡng
        uint amount_to_threshold = (loan.credit_left - credit_threshold) + estimate_interest;

        // Kiểm tra có đủ số dư UST để trả nợ
        require(balancesUST[msg.sender] >= amount_to_threshold, "You do not have Insufficient UST balance to pay to threshold");    

        // Cập nhật số dư nợ còn lại
        loan.credit_left = credit_threshold;

        // Cập nhật thời gian trả nợ cuối cùng
        loan.last_payment_timestamp = now;

       // Trừ số dư UST của borrower và cộng số dư UST cho lender
        doTransferUST(msg.sender, loan.lender_public_key, amount_to_threshold);
    }

    function prePayLoan(uint loan_id) public {
         // Kiểm tra loan_index hợp lệ
        uint loan_index = loansIndexMap[loan_id];
        require(loan_index != 0, "Invalid loan id");

        // Lấy khoản vay của borrower
        Loan memory loan = loans[loan_index];

        unit now = block.timestamp;
        // Kiểm tra thời gian vay chưa kết thúc
        uint time_left = loan.end_timestamp - now;
        require(time_left > 0, "Loan duration has ended");

        /// STEP1 : Tính số tiền để về gốc ngưỡng

        // Tính gốc ngưỡng hiện tại
        unit credit_threshold = loan.credit_amount / loan.duration_in_months * (time_left / (30 days) + 1);

        // Tính lãi suất ước tính
        uint estimate_interest = calInterest(loan.credit_left, loan.interest_rate_per_month, now - loan.last_payment_timestamp);

        // Tính số tiền cần trả để về ngưỡng
        uint amount_to_threshold = (loan.credit_left - credit_threshold) + estimate_interest;

        /// STEP2 : Tính tổng lãi còn lại từ gốc ngưỡng đến hết hạn

        uint totalInterest = 0;
        // Tính lãi gốc ngưỡng 
        uint threshold_time_left = (loan.end_timestamp - now) % (30 days);
        totalInterest += calInterest(credit_threshold, loan.interest_rate_per_month, threshold_time_left);

        // Tính lãi các tháng còn lại
        uint months_left = time_left / (30 days);
        // Sử dụng công thức tổng lãi của dãy số cộng
        totalInterest += loan.credit_amount / loan.duration_in_months * loan.interest_rate_per_month * months_left * (months_left + 1) / 2;

        /// STEP3 : Tính tổng số tiền cần trả để tất toán khoản vay

        // Tính tổng số tiền cần trả sau khi áp dụng chiết khấu trả sớm
        uint total_payment = (loan.credit_left + totalInterest) * (100 - PREPAY_DISCOUNT_RATE) / 100;

        // Kiểm tra có đủ số dư UST để trả nợ
        require(balancesUST[msg.sender] >= total_payment, "You do not have Insufficient UST balance to prepay the loan");

        // Cập nhật số dư nợ còn lại
        loan.credit_left = 0;
        // Cập nhật thời gian trả nợ cuối cùng
        loan.last_payment_timestamp = block.timestamp;

        // Trừ số dư UST của borrower và cộng số dư UST cho lender
        doTransferUST(msg.sender, loan.lender_public_key, total_payment);
        // Trả lại số dư ETH thế chấp
        balancesETH[loan.borrower_public_key] += loan.eth_collateral_amount;

        // Xóa khoản vay khỏi danh sách 
        deleteLoan(loan.id, loan_index);
    }

    function liquidateLoan(uint loan_id, uint amount) public {
        // Kiểm tra số dư UST của người thanh lý đủ để thanh lý
        require(balancesUST[msg.sender] >= amount, "You do not have Insufficient UST balance to liquidate the loan");

        // Lấy index khoản vay từ id và kiểm tra hợp lệ
        uint loan_index = loansIndexMap[loan_id];
        require(loan_index != 0, "Invalid loan id");
       
        // Lấy khoản vay của borrower
        Loan memory loan = loans[loan_index];
      
        // Điều kiện thanh lý khoản vay
        uint now = block.timestamp;

        // Có thể thanh lý nếu thời gian vay đã kết thúc mà borrower chưa trả nợ
        uint time_left = loan.end_timestamp - now;
        if(time_left <= 0 && loan.credit_left > 0) {
            uint acceptable_amount = loan.credit_left;
            if(amount > acceptable_amount) {
                amount = acceptable_amount;
            }

            // Tính số ETH nhận được sau khi thanh lý với chiết khấu
            uint eth_received = acceptable_amount * 100 / (UST_TO_ETH_RATE * (100 - LIQUIDATION_DISCOUNT_RATE));

            // Thêm số dư ETH của người thanh lý và trừ số ETH thế chấp của borrower
            loan.eth_collateral_amount -= eth_received;
            balancesETH[msg.sender] += eth_received;

            // Truyển số dư UST của người thanh lý cho lender
            transferUST(msg.sender, loan.lender_public_key, acceptable_amount);

            return;
        }

        // Có thể thanh lý nếu tỷ lệ dư nợ trên giá trị tài sản thế chấp vượt quá giới hạn thanh lý 
        uint estimated_interest = calInterest(loan.credit_left, loan.interest_rate_per_month, now - loan.last_payment_timestamp);
        uint totalDebt = loan.credit_left + estimated_interest;
        uint loan_to_collateral_ratio = totalDebt * 100 / (loan.eth_collateral_amount * UST_TO_ETH_RATE);
        require(loan_to_collateral_ratio >= LIQUIDATION_THRESHOLD, "Loan to collateral ratio is below liquidation threshold");
           
        // Tính số tiền để tỉ lệ LTV về dưới ngưỡng thanh lý
        uint amount_to_liquidate = calAmountToLiquidate(loan.eth_collateral_amount, totalDebt, LIQUIDATION_DISCOUNT_RATE, LIQUIDATION_THRESHOLD);

        // Xác định số tiền thanh lý chấp nhận được (không vượt quá số tiền cần thanh lý)
        uint acceptable_amount = amount;
        if(amount > amount_to_liquidate) acceptable_amount = amount_to_liquidate;

        // Tính số ETH nhận được sau khi thanh lý với chiết khấu
        uint eth_received = acceptable_amount * 100 / (UST_TO_ETH_RATE * (100 - LIQUIDATION_DISCOUNT_RATE));

        // Thêm số dư ETH của người thanh lý và trừ số ETH thế chấp của borrower
        balancesETH[msg.sender] += eth_received;
        loan.eth_collateral_amount -= eth_received;

        // Cập nhật số dư nợ còn lại của borrower
        loan.credit_left -= acceptable_amount - estimated_interest;

        // Cập nhật thời gian trả nợ cuối cùng
        loan.last_payment_timestamp = now;

        // Truyển số dư UST của người thanh lý cho lender
        transferUST(msg.sender, loan.lender_public_key, acceptable_amount);
    }


    // Hàm tính số tiền cần thanh lý để về dưới ngưỡng thanh lý
    // (current_credit - x) / (collateral_value - x * (1 + collateral_bonus)) = liquidation_threshold
    function calAmountToLiquidate(uint current_collateral, uint current_credit, uint collateral_bonus, uint liquidation_threshold) {
        uint collateral_value = current_collateral * UST_TO_ETH_RATE;
        uint numerator = current_credit - (liquidation_threshold / 100 * collateral_value );
        uint denominator = 1 - (liquidation_threshold / 100 * (1 + collateral_bonus / 100));
        uint amount_to_liquidate = numerator * 100 / denominator;
        return amount_to_liquidate;
    }
    

    // function createApplication(uint duration, uint interest_rate, uint creadit_amount, string calldata other_data) public {
    //     // Check that the sender is a registered borrower
    //     require(borrowers[msg.sender].EXISTS == true, "Only borrowers can create applications");

    //     // Ensure the borrower does not have an ongoing loan or application
    //     require(hasOngoingLoan[msg.sender] == false, "You already have an ongoing loan");
    //     require(hasOnGoingApplication[msg.sender] == 0, "You already have an ongoing application");

    //     // Create a new loan application
    //     Application memory application;
    //     application.borrower_public_key = msg.sender;
    //     application.duration = duration;
    //     application.interest_rate = interest_rate;
    //     application.credit_amount = creadit_amount;
    //     application.other_data = other_data;
    //     application.isOpen = true;
    //     applications.push(application);

    //     hasOnGoingApplication[msg.sender] = applications.length; // Store application index + 1
    // }

    // function createLender(string calldata name) public {
    //     // Create a new lender
    //     Lender memory lender;
    //     lender.name = name;
    //     lender.lender_public_key = msg.sender;
    //     lender.EXISTS = true;

    //     // Ensure the sender is not already a borrower
    //     require(borrowers[msg.sender].EXISTS != true);

    //     // Store the lender
    //     lenders[msg.sender] = lender;

    //     // Initialize lender's investment status and balance
    //     hasOngoingInvestment[msg.sender] = false;
    //     balances[msg.sender] = 0; // Initial balance
    // }

    // function createBorrower(string calldata name) public {
    //     // Create a new borrower
    //     Borrower memory borrower;
    //     borrower.name = name;
    //     borrower.borrower_public_key = msg.sender;
    //     borrower.EXISTS = true;

    //     // Ensure the sender is not already a lender
    //     require(lenders[msg.sender].EXISTS != true);

    //     // Store the borrower
    //     borrowers[msg.sender] = borrower;

    //     // Initialize borrower's balance
    //     balances[msg.sender] = 0; // Initial balance
    // }



    function grantLoan(uint application_index) public {
        // Validate application index
        require(application_index < applications.length, "Invalid application index");
        Application memory application = applications[application_index];

        // Check that the sender is a registered lender
        require(lenders[msg.sender].EXISTS == true, "Only lenders can grant loans");

        // Ensure the lender does not have an ongoing investment
        // Lender can only fund one loan at a time
        require(hasOngoingInvestment[msg.sender] == false, "You already have an ongoing investment");

        // Ensure lender has enough balance to fund the loan
        require(balances[msg.sender] >= application.credit_amount, "Insufficient balance to fund the loan");

        // Transfer funds from lender to borrower
        balances[msg.sender] -= application.credit_amount;
        balances[application.borrower_public_key] += application.credit_amount;

        // Record the loan and investment
        loans.push(Loan({
            borrower_public_key: application.borrower_public_key,
            lender_public_key: msg.sender,
            duration: application.duration,
            interest_rate: application.interest_rate,
            credit_amount: application.credit_amount,
            other_data: application.other_data,
            EXISTS: true
        }));

        // Close the application  
        applications[application_index].isOpen = false;

        // Mark the borrower as having an ongoing loan
        hasOngoingLoan[application.borrower_public_key] = true;

        // Mark the lender as having an ongoing investment  
        hasOngoingInvestment[msg.sender] = true;

        // Clear the borrower's ongoing application status
        hasOnGoingApplication[application.borrower_public_key] = 0;
    }

    function repayLoan(uint amount, uint estimatedInterest)

}

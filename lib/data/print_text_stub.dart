/// Not available outside the browser: the caller shows "Copy" instead.
bool printText(String text, {int width = 32, String title = 'Receipt'}) => false;

/// Not available outside the browser.
bool printBillInPage(String svg,
        {required double paperMm, required double widthMm, required double heightMm, String title = 'Bill'}) =>
    false;

/// Not available outside the browser.
bool printTextInPage(String text, {int width = 32, String title = 'Receipt'}) => false;

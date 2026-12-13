class InboxToolbarMetrics {
  InboxToolbarMetrics._();

  static double heightFor(double screenWidth) =>
      (screenWidth * 0.023).clamp(40.0, 48.0);

  static double fontSizeFor(double screenWidth) =>
      (screenWidth * 0.0073).clamp(12.0, 15.0);

  static double iconSizeFor(double screenWidth) =>
      (screenWidth * 0.0095).clamp(16.0, 20.0);

  static double checkSizeFor(double screenWidth) =>
      (screenWidth * 0.0105).clamp(16.0, 22.0);

  static double searchWidthFor(double availableWidth) =>
      (availableWidth * 0.22).clamp(96.0, availableWidth * 0.28);
}

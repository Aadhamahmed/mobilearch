class AppConfig {
  AppConfig._();
  static const String baseUrl =
      'https://milplatform.army.mil/ArchiveApi/api/ArchiveMobile/';

  static const String trustedHost = 'milplatform.army.mil';

  /// خدمة التحويل الصوتي الداخلية (Voice-to-Text).
  static const String vttHost = 'vtt.edu.ai.mil';
  static const String vttTranscribeUrl =
      'https://vtt.edu.ai.mil:8000/transcribe';

  /// PEM file for the server/intermediate CA (place in assets/certs/).
  static const String caCertificateAsset = 'assets/certs/milplatform_ca.pem';

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 30);
  static const Duration vttSendTimeout = Duration(minutes: 2);
  static const Duration vttReceiveTimeout = Duration(minutes: 3);

  /// مهلة أطول لطلبات GETFILES (ملفات PDF كبيرة).
  static const Duration fileDownloadReceiveTimeout = Duration(seconds: 90);
}

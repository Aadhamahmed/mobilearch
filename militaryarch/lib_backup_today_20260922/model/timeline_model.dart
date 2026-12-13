class TimelineModel {
  final int id;
  final String documentId;
  final String sender;
  final String senderDate;
  final String senderTime;
  final String receiver;
  final String receiverDate;
  final String receiverTime;

  TimelineModel({
    required this.id,
    required this.documentId,
    required this.sender,
    required this.senderDate,
    required this.senderTime,
    required this.receiver,
    required this.receiverDate,
    required this.receiverTime,
  });

  factory TimelineModel.fromMap(Map<String, dynamic> map) {
    return TimelineModel(
      id: map['id'] ?? 0,
      documentId: map['document_id'] ?? '',
      sender: map['sender'] ?? '',
      senderDate: map['sender_date'] ?? '',
      senderTime: map['sender_time'] ?? '',
      receiver: map['receiver'] ?? '',
      receiverDate: map['receiver_date'] ?? '',
      receiverTime: map['receiver_time'] ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'document_id': documentId,
      'sender': sender,
      'sender_date': senderDate,
      'sender_time': senderTime,
      'receiver': receiver,
      'receiver_date': receiverDate,
      'receiver_time': receiverTime,
    };
  }
} 
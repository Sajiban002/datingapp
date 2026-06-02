import 'dart:convert';

import 'package:dating_app/config/api_config.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:http/http.dart' as http;

class PaymentResult {
  PaymentResult({
    required this.success,
    this.orderId,
    this.brand,
    this.last4,
    this.error,
    this.reachedServer = true,
  });

  final bool success;
  final String? orderId;
  final String? brand;
  final String? last4;
  final String? error;

  final bool reachedServer;
}

class PaymentApiService {
  PaymentApiService._();
  static final PaymentApiService instance = PaymentApiService._();

  static const _tag = 'PaymentApi';

  Future<PaymentResult> pay({
    required String email,
    String? uid,
    required String plan,
    required String tier,
    required int months,
    required int amount,
    required String currency,
    required String last4,
    required String brand,
    String? recipientName,
  }) async {
    try {
      final resp = await http
          .post(
            ApiConfig.payUri(),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'email': email,
              if (uid != null) 'uid': uid,
              'plan': plan,
              'tier': tier,
              'months': months,
              'amount': amount,
              'currency': currency,
              'card': {'last4': last4, 'brand': brand},
              if (recipientName != null) 'recipient_name': recipientName,
            }),
          )
          .timeout(const Duration(seconds: 12));

      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      if (resp.statusCode == 200 && data['success'] == true) {
        return PaymentResult(
          success: true,
          orderId: data['order_id'] as String?,
          brand: data['brand'] as String?,
          last4: data['last4'] as String?,
        );
      }
      return PaymentResult(
        success: false,
        error: data['error'] as String? ?? 'payment_failed',
      );
    } catch (e) {
      AppLogger.w(_tag, 'pay request failed: $e');
      return PaymentResult(success: false, error: 'network', reachedServer: false);
    }
  }
}

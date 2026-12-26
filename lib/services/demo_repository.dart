import 'package:flutter/foundation.dart';

import 'package:highway_help/models/mechanic_offer.dart';
import 'package:highway_help/models/job_request.dart';
import 'package:highway_help/models/admin_record.dart';

class DemoRepository {
  DemoRepository._();

  static final offers = ValueNotifier<List<MechanicOffer>>(<MechanicOffer>[
    MechanicOffer(
      requestId: 'HH-1001',
      mechanicName: 'Rahul Patel',
      visitCharge: 300,
      repairCharge: 450,
      arrivalMinutes: 20,
    ),
  ]);
  static final acceptedOffer = ValueNotifier<MechanicOffer?>(null);
  static final jobStatus = ValueNotifier<JobStatus>(JobStatus.accepted);
  static const startCode = '4821';
  static final chatMessages = ValueNotifier<List<String>>(<String>[
    'Mechanic: I am checking the nearest safe stopping point.',
  ]);
  static final extraCharge = ValueNotifier<int>(0);
  static final extraChargeApproved = ValueNotifier<bool>(false);
  static final paymentMethod = ValueNotifier<String?>(null);
  static final paymentStatus = ValueNotifier<String>('pending');
  static final mechanicApplications = ValueNotifier<List<MechanicApplication>>(
    <MechanicApplication>[
      const MechanicApplication(
        name: 'Rahul Patel',
        phone: '+91 98765 43210',
        services: 'Puncture, Battery',
        approved: false,
      ),
      const MechanicApplication(
        name: 'Amit Shah',
        phone: '+91 98240 11111',
        services: 'Fuel, Towing',
        approved: false,
      ),
    ],
  );
  static final complaints = ValueNotifier<List<ComplaintRecord>>(
    <ComplaintRecord>[
      const ComplaintRecord(
        id: 'CMP-1001',
        description: 'Mechanic arrived 30 minutes late',
        resolved: false,
      ),
    ],
  );

  static void addOffer(MechanicOffer offer) {
    offers.value = <MechanicOffer>[...offers.value, offer];
  }

  static void acceptOffer(MechanicOffer offer) {
    acceptedOffer.value = offer;
  }

  static void sendChatMessage(String message) {
    chatMessages.value = <String>[...chatMessages.value, message];
  }

  static void requestExtraCharge(int amount) {
    extraCharge.value = amount;
    extraChargeApproved.value = false;
  }

  static void approveExtraCharge() {
    extraChargeApproved.value = true;
  }

  static void setCashPaid() {
    paymentMethod.value = 'cash';
    paymentStatus.value = 'demo_paid';
    jobStatus.value = JobStatus.paid;
  }

  static void setRazorpayPending() {
    paymentMethod.value = 'razorpay_test';
    paymentStatus.value = 'checkout_success_pending_server_verification';
  }

  static void setMechanicApproved(String phone, bool approved) {
    mechanicApplications.value = mechanicApplications.value
        .map(
          (application) => application.phone == phone
              ? application.copyWith(approved: approved)
              : application,
        )
        .toList();
  }

  static void setComplaintResolved(String id) {
    complaints.value = complaints.value
        .map(
          (complaint) => complaint.id == id
              ? complaint.copyWith(resolved: true)
              : complaint,
        )
        .toList();
  }
}

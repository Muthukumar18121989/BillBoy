import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/injection_container.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/either.dart';
import '../../../core/errors/failures.dart';
import '../../../domain/entities/bill_entity.dart';
import '../../../domain/repositories/bill_repository.dart';

/// Lists the user's own warranties that end in the next 90 days.
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final Future<Either<Failure, List<BillEntity>>> _expiring =
      sl<BillRepository>().getExpiringWarranties(90);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: FutureBuilder(
        future: _expiring,
        builder: (context, snapshot) {
          final result = snapshot.data;
          if (result == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return result.fold(
            (_) => const Center(
              child: Text('Could not load your warranty alerts.'),
            ),
            (bills) => bills.isEmpty
                ? const Center(
                    child: Text('No warranties end in the next 90 days.'),
                  )
                : ListView(
                    padding: const EdgeInsets.all(20),
                    children: [for (final b in bills) _tile(context, b)],
                  ),
          );
        },
      ),
    );
  }

  Widget _tile(BuildContext context, BillEntity bill) {
    final days = bill.warrantyEndDate!.difference(DateTime.now()).inDays;
    final color = days <= 30 ? AppColors.error : AppColors.warning;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.shield_outlined, color: color),
        ),
        title: Text(
          'Warranty expiring: ${bill.productName}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        subtitle: Text(
          days == 0
              ? 'Less than a day remaining'
              : '$days day${days == 1 ? '' : 's'} remaining',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        onTap: () => context.push('/bill/${bill.id}', extra: bill),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:trufi_core_interfaces/trufi_core_interfaces.dart';
import 'package:trufi_core_routing/trufi_core_routing.dart';

import 'l10n/app_localizations.dart';

/// Notices for the area covered by the Cochabamba application.
class TrufiBolNoticesScreen extends TrufiScreen {
  TrufiBolNoticesScreen({required this.client});

  final TrufiBolClient client;

  @override
  String get id => 'trufibol_notices';

  @override
  String get path => '/trufibol-notices';

  @override
  Widget Function(BuildContext) get builder =>
      (_) => _NoticesContent(client: client);

  @override
  List<LocalizationsDelegate> get localizationsDelegates => [];

  @override
  ScreenMenuItem get menuItem =>
      const ScreenMenuItem(icon: Icons.campaign_outlined, order: 450);

  @override
  String getLocalizedTitle(BuildContext context) =>
      AppLocalizations.of(context)!.noticesTitle;
}

class _NoticesContent extends StatefulWidget {
  const _NoticesContent({required this.client});
  final TrufiBolClient client;

  @override
  State<_NoticesContent> createState() => _NoticesContentState();
}

class _NoticesContentState extends State<_NoticesContent> {
  late Future<TrufiBolNotices> _notices;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _notices = widget.client.notices(
      position: const TrufiLatLng(-17.3988354, -66.1626903),
      radiusKm: 20,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return FutureBuilder<TrufiBolNotices>(
      future: _notices,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l10n.noticesError),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => setState(_load),
                  child: Text(l10n.noticesRetry),
                ),
              ],
            ),
          );
        }
        final notices = snapshot.requireData.notices;
        if (notices.isEmpty) return Center(child: Text(l10n.noticesEmpty));
        final dateFormat = DateFormat.yMMMd(
          Localizations.localeOf(context).toString(),
        ).add_Hm();
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: notices.length,
          itemBuilder: (context, index) {
            final notice = notices[index];
            return Card(
              child: ListTile(
                title: Text(notice.title),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notice.active ? l10n.noticesActive : l10n.noticesUpcoming,
                    ),
                    if (notice.place != null && notice.place!.isNotEmpty)
                      Text(notice.place!),
                    if (notice.text != null && notice.text!.isNotEmpty)
                      Text(notice.text!),
                    Text(dateFormat.format(notice.validFrom.toLocal())),
                    if (notice.validTo != null)
                      Text(dateFormat.format(notice.validTo!.toLocal())),
                    Text(notice.authority),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

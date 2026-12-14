// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get mapStandardOffline => 'Standard (offline)';

  @override
  String get mapStandardOfflineDesc => 'Standard offline map';

  @override
  String get mapLightOffline => 'Light (offline)';

  @override
  String get mapLightOfflineDesc => 'Light offline map';

  @override
  String get mapDarkOffline => 'Dark (offline)';

  @override
  String get mapDarkOfflineDesc => 'Dark offline map';

  @override
  String get mapColorfulOffline => 'Colorful (offline)';

  @override
  String get mapColorfulOfflineDesc => 'Colorful offline map';

  @override
  String get mapLightOnline => 'Light (online)';

  @override
  String get mapLightOnlineDesc => 'Light online map';

  @override
  String get mapStandardOnline => 'Standard (online)';

  @override
  String get mapStandardOnlineDesc => 'Standard online map';

  @override
  String get mapDarkOnline => 'Dark (online)';

  @override
  String get mapDarkOnlineDesc => 'Dark online map';

  @override
  String get mapColorfulOnline => 'Colorful (online)';

  @override
  String get mapColorfulOnlineDesc => 'Colorful online map';

  @override
  String get faresUrbanCercadoTitle => 'Urban fare (Cercado)';

  @override
  String get faresGeneralUsers => 'General public';

  @override
  String get faresSecondaryUniversityStudent => 'Secondary/university student';

  @override
  String get faresPrimaryStudent => 'Primary school student';

  @override
  String get faresSenior => 'Senior citizen';

  @override
  String get faresDisability => 'Person with a disability';

  @override
  String get faresCercadoNotes => 'Provisional fare in force for urban services inside the Cercado. The amount charged by some operators may differ.';

  @override
  String get trufiBolConsentTitle => 'Arrivals with TrufiBol';

  @override
  String get trufiBolConsentBody => 'To find nearby arrivals, Trufi will send your coordinates to TrufiBol (api.trufibol.com) while you use this feature in the foreground. Municipal notices use the configured municipality. Accepting enables these queries for this session; location permission is requested separately. You can continue using the planner without enabling TrufiBol.';

  @override
  String get trufiBolConsentAccept => 'Accept for this session';

  @override
  String get trufiBolConsentDecline => 'Continue without TrufiBol';
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_hi.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'gen/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('hi'),
  ];

  /// No description provided for @appName.
  ///
  /// In hi, this message translates to:
  /// **'सारथी'**
  String get appName;

  /// Home screen greeting
  ///
  /// In hi, this message translates to:
  /// **'नमस्ते'**
  String get homeGreeting;

  /// No description provided for @homeTalk.
  ///
  /// In hi, this message translates to:
  /// **'बात करें'**
  String get homeTalk;

  /// No description provided for @homeFarmBooks.
  ///
  /// In hi, this message translates to:
  /// **'खेत का हिसाब'**
  String get homeFarmBooks;

  /// No description provided for @homePrices.
  ///
  /// In hi, this message translates to:
  /// **'मंडी भाव'**
  String get homePrices;

  /// No description provided for @homeDiagnosis.
  ///
  /// In hi, this message translates to:
  /// **'फसल की जाँच'**
  String get homeDiagnosis;

  /// No description provided for @homeBriefing.
  ///
  /// In hi, this message translates to:
  /// **'आज की ख़बर'**
  String get homeBriefing;

  /// No description provided for @orbTitle.
  ///
  /// In hi, this message translates to:
  /// **'सारथी सुन रहा है'**
  String get orbTitle;

  /// No description provided for @farmBooksTitle.
  ///
  /// In hi, this message translates to:
  /// **'खेत का हिसाब'**
  String get farmBooksTitle;

  /// No description provided for @priceAnalysisTitle.
  ///
  /// In hi, this message translates to:
  /// **'मंडी भाव'**
  String get priceAnalysisTitle;

  /// No description provided for @diagnosisTitle.
  ///
  /// In hi, this message translates to:
  /// **'फसल की जाँच'**
  String get diagnosisTitle;

  /// No description provided for @briefingTitle.
  ///
  /// In hi, this message translates to:
  /// **'आज की ख़बर'**
  String get briefingTitle;

  /// No description provided for @placeholderComingSoon.
  ///
  /// In hi, this message translates to:
  /// **'जल्द आ रहा है'**
  String get placeholderComingSoon;

  /// No description provided for @languageToggle.
  ///
  /// In hi, this message translates to:
  /// **'भाषा बदलें'**
  String get languageToggle;

  /// No description provided for @cardSpeak.
  ///
  /// In hi, this message translates to:
  /// **'सुनाओ'**
  String get cardSpeak;

  /// No description provided for @cardAsOf.
  ///
  /// In hi, this message translates to:
  /// **'{date} तक की जानकारी'**
  String cardAsOf(String date);

  /// No description provided for @cardStale.
  ///
  /// In hi, this message translates to:
  /// **'पुराना भाव'**
  String get cardStale;

  /// No description provided for @cardConfirm.
  ///
  /// In hi, this message translates to:
  /// **'सही है'**
  String get cardConfirm;

  /// No description provided for @cardCancel.
  ///
  /// In hi, this message translates to:
  /// **'रद्द करो'**
  String get cardCancel;

  /// No description provided for @cardEdit.
  ///
  /// In hi, this message translates to:
  /// **'बदलो'**
  String get cardEdit;

  /// No description provided for @cardUndo.
  ///
  /// In hi, this message translates to:
  /// **'वापस लो'**
  String get cardUndo;

  /// No description provided for @cardSaved.
  ///
  /// In hi, this message translates to:
  /// **'लिख दिया'**
  String get cardSaved;

  /// No description provided for @cardCancelled.
  ///
  /// In hi, this message translates to:
  /// **'एंट्री रद्द हुई'**
  String get cardCancelled;

  /// No description provided for @cardVoided.
  ///
  /// In hi, this message translates to:
  /// **'एंट्री हटा दी'**
  String get cardVoided;

  /// No description provided for @cardMissing.
  ///
  /// In hi, this message translates to:
  /// **'कुछ जानकारी बाकी है'**
  String get cardMissing;

  /// No description provided for @cardTotal.
  ///
  /// In hi, this message translates to:
  /// **'कुल'**
  String get cardTotal;

  /// No description provided for @cardBalance.
  ///
  /// In hi, this message translates to:
  /// **'बाकी'**
  String get cardBalance;

  /// No description provided for @cardEarned.
  ///
  /// In hi, this message translates to:
  /// **'कमाया'**
  String get cardEarned;

  /// No description provided for @cardPaid.
  ///
  /// In hi, this message translates to:
  /// **'दिया'**
  String get cardPaid;

  /// No description provided for @cardSales.
  ///
  /// In hi, this message translates to:
  /// **'बिक्री'**
  String get cardSales;

  /// No description provided for @cardCosts.
  ///
  /// In hi, this message translates to:
  /// **'खर्चा'**
  String get cardCosts;

  /// No description provided for @cardProfit.
  ///
  /// In hi, this message translates to:
  /// **'फ़ायदा'**
  String get cardProfit;

  /// No description provided for @cardDuesToPay.
  ///
  /// In hi, this message translates to:
  /// **'देना है'**
  String get cardDuesToPay;

  /// No description provided for @cardDuesToReceive.
  ///
  /// In hi, this message translates to:
  /// **'लेना है'**
  String get cardDuesToReceive;

  /// No description provided for @cardMonthTotals.
  ///
  /// In hi, this message translates to:
  /// **'{month} का हिसाब'**
  String cardMonthTotals(String month);

  /// No description provided for @cardPricePerQuintal.
  ///
  /// In hi, this message translates to:
  /// **'{price} क्विंटल'**
  String cardPricePerQuintal(String price);

  /// No description provided for @cardPriceRange.
  ///
  /// In hi, this message translates to:
  /// **'{min} से {max}'**
  String cardPriceRange(String min, String max);

  /// No description provided for @cardChangeUp.
  ///
  /// In hi, this message translates to:
  /// **'{amount} ऊपर'**
  String cardChangeUp(String amount);

  /// No description provided for @cardChangeDown.
  ///
  /// In hi, this message translates to:
  /// **'{amount} नीचे'**
  String cardChangeDown(String amount);

  /// No description provided for @cardTrend.
  ///
  /// In hi, this message translates to:
  /// **'{days} दिन में {pct}% {direction, select, up{ऊपर} down{नीचे} other{बराबर}}'**
  String cardTrend(num days, num pct, String direction);

  /// No description provided for @cardHigh.
  ///
  /// In hi, this message translates to:
  /// **'सबसे ऊँचा'**
  String get cardHigh;

  /// No description provided for @cardLow.
  ///
  /// In hi, this message translates to:
  /// **'सबसे नीचा'**
  String get cardLow;

  /// No description provided for @cardBestMandi.
  ///
  /// In hi, this message translates to:
  /// **'सबसे अच्छी'**
  String get cardBestMandi;

  /// No description provided for @cardGapBelow.
  ///
  /// In hi, this message translates to:
  /// **'{amount} कम'**
  String cardGapBelow(String amount);

  /// No description provided for @cardPickOne.
  ///
  /// In hi, this message translates to:
  /// **'एक चुनें'**
  String get cardPickOne;

  /// No description provided for @cardLikelyProblem.
  ///
  /// In hi, this message translates to:
  /// **'संभावित समस्या'**
  String get cardLikelyProblem;

  /// No description provided for @cardConfidence.
  ///
  /// In hi, this message translates to:
  /// **'{level, select, high{पक्की} medium{शायद} other{कम संभावना}}'**
  String cardConfidence(String level);

  /// No description provided for @cardRemedyActions.
  ///
  /// In hi, this message translates to:
  /// **'क्या करें'**
  String get cardRemedyActions;

  /// No description provided for @cardDose.
  ///
  /// In hi, this message translates to:
  /// **'मात्रा'**
  String get cardDose;

  /// No description provided for @cardPpe.
  ///
  /// In hi, this message translates to:
  /// **'सुरक्षा'**
  String get cardPpe;

  /// No description provided for @cardPhi.
  ///
  /// In hi, this message translates to:
  /// **'कटाई से कम से कम {days} दिन पहले'**
  String cardPhi(num days);

  /// No description provided for @cardOrganic.
  ///
  /// In hi, this message translates to:
  /// **'जैविक उपाय'**
  String get cardOrganic;

  /// No description provided for @cardWatchFor.
  ///
  /// In hi, this message translates to:
  /// **'ध्यान रखें'**
  String get cardWatchFor;

  /// No description provided for @cardEscalateTitle.
  ///
  /// In hi, this message translates to:
  /// **'विशेषज्ञ से बात करें'**
  String get cardEscalateTitle;

  /// No description provided for @cardCall.
  ///
  /// In hi, this message translates to:
  /// **'{name} को फ़ोन करें'**
  String cardCall(String name);

  /// No description provided for @cardRoundupTitle.
  ///
  /// In hi, this message translates to:
  /// **'आज का सार'**
  String get cardRoundupTitle;

  /// No description provided for @cardBriefingTitle.
  ///
  /// In hi, this message translates to:
  /// **'{date} की ख़बर'**
  String cardBriefingTitle(String date);

  /// No description provided for @cardDues.
  ///
  /// In hi, this message translates to:
  /// **'बाकी रकम'**
  String get cardDues;

  /// No description provided for @cardTodos.
  ///
  /// In hi, this message translates to:
  /// **'आज के काम'**
  String get cardTodos;

  /// No description provided for @cardTodo.
  ///
  /// In hi, this message translates to:
  /// **'{code, select, send_plot_photo{{plot} की फोटो भेजें} other{काम बाकी है}}'**
  String cardTodo(String code, String plot);

  /// No description provided for @cardNotice.
  ///
  /// In hi, this message translates to:
  /// **'{code, select, crop_advice{यह सलाह सामान्य है। दवा डालने से पहले लेबल पढ़ें।} other{ध्यान दें}}'**
  String cardNotice(String code);

  /// No description provided for @cardProfileTitle.
  ///
  /// In hi, this message translates to:
  /// **'आपकी जानकारी'**
  String get cardProfileTitle;

  /// No description provided for @cardWorkers.
  ///
  /// In hi, this message translates to:
  /// **'मज़दूर'**
  String get cardWorkers;

  /// No description provided for @cardCrops.
  ///
  /// In hi, this message translates to:
  /// **'फसल'**
  String get cardCrops;

  /// No description provided for @cardMandis.
  ///
  /// In hi, this message translates to:
  /// **'मंडी'**
  String get cardMandis;

  /// No description provided for @cardAcres.
  ///
  /// In hi, this message translates to:
  /// **'{acres} एकड़'**
  String cardAcres(num acres);

  /// No description provided for @cardKind.
  ///
  /// In hi, this message translates to:
  /// **'{kind, select, labour_payment{मज़दूरी दी} labour_advance{पेशगी} work_day{काम का दिन} piece_work{ठेके का काम} input_purchase{सामान खरीदा} udhaar_repayment{उधार चुकाया} sale{बिक्री} other_expense{दूसरा खर्चा} other_income{दूसरी कमाई} worker_terms{मज़दूर की शर्तें} other{एंट्री}}'**
  String cardKind(String kind);

  /// No description provided for @cardCategory.
  ///
  /// In hi, this message translates to:
  /// **'{category, select, labour{मज़दूरी} fertiliser{खाद} seed{बीज} spray{दवा} diesel{डीज़ल} equipment_rent{मशीन किराया} peshgi{पेशगी} other{दूसरा}}'**
  String cardCategory(String category);

  /// No description provided for @cardVoidedTag.
  ///
  /// In hi, this message translates to:
  /// **'हटाई गई'**
  String get cardVoidedTag;

  /// No description provided for @orbTapToTalk.
  ///
  /// In hi, this message translates to:
  /// **'बोलने के लिए छुएँ'**
  String get orbTapToTalk;

  /// No description provided for @orbConnecting.
  ///
  /// In hi, this message translates to:
  /// **'जुड़ रहा है…'**
  String get orbConnecting;

  /// No description provided for @orbListening.
  ///
  /// In hi, this message translates to:
  /// **'सुन रहा हूँ'**
  String get orbListening;

  /// No description provided for @orbSpeaking.
  ///
  /// In hi, this message translates to:
  /// **'सारथी बोल रहा है'**
  String get orbSpeaking;

  /// No description provided for @orbReconnecting.
  ///
  /// In hi, this message translates to:
  /// **'फिर से जुड़ रहा है…'**
  String get orbReconnecting;

  /// No description provided for @orbDegraded.
  ///
  /// In hi, this message translates to:
  /// **'नेटवर्क में दिक्कत है। कृपया बटन से काम करें या दोबारा कोशिश करें।'**
  String get orbDegraded;

  /// No description provided for @orbRetry.
  ///
  /// In hi, this message translates to:
  /// **'दोबारा कोशिश करें'**
  String get orbRetry;

  /// No description provided for @orbEnd.
  ///
  /// In hi, this message translates to:
  /// **'बंद करें'**
  String get orbEnd;

  /// No description provided for @orbHoldToTalk.
  ///
  /// In hi, this message translates to:
  /// **'दबाकर बोलें'**
  String get orbHoldToTalk;

  /// No description provided for @orbHoldToTalkMode.
  ///
  /// In hi, this message translates to:
  /// **'दबाकर बोलने का तरीका'**
  String get orbHoldToTalkMode;

  /// No description provided for @orbMicDenied.
  ///
  /// In hi, this message translates to:
  /// **'माइक की अनुमति चाहिए'**
  String get orbMicDenied;

  /// No description provided for @orbCutOff.
  ///
  /// In hi, this message translates to:
  /// **'(बीच में रोका)'**
  String get orbCutOff;

  /// No description provided for @orbAgentWorking.
  ///
  /// In hi, this message translates to:
  /// **'{agent} काम कर रहा है'**
  String orbAgentWorking(String agent);

  /// No description provided for @agentMandi.
  ///
  /// In hi, this message translates to:
  /// **'मंडी'**
  String get agentMandi;

  /// No description provided for @agentHisaab.
  ///
  /// In hi, this message translates to:
  /// **'हिसाब'**
  String get agentHisaab;

  /// No description provided for @agentCrop.
  ///
  /// In hi, this message translates to:
  /// **'फसल डॉक्टर'**
  String get agentCrop;

  /// No description provided for @agentSarathi.
  ///
  /// In hi, this message translates to:
  /// **'सारथी'**
  String get agentSarathi;

  /// No description provided for @authPrompt.
  ///
  /// In hi, this message translates to:
  /// **'अपना मोबाइल नंबर बताइए'**
  String get authPrompt;

  /// No description provided for @authPhoneLabel.
  ///
  /// In hi, this message translates to:
  /// **'मोबाइल नंबर'**
  String get authPhoneLabel;

  /// No description provided for @authSendCode.
  ///
  /// In hi, this message translates to:
  /// **'कोड भेजें'**
  String get authSendCode;

  /// No description provided for @authCodeSent.
  ///
  /// In hi, this message translates to:
  /// **'{phone} पर कोड भेजा गया'**
  String authCodeSent(String phone);

  /// No description provided for @authCodeLabel.
  ///
  /// In hi, this message translates to:
  /// **'6 अंकों का कोड'**
  String get authCodeLabel;

  /// No description provided for @authVerify.
  ///
  /// In hi, this message translates to:
  /// **'पक्का करें'**
  String get authVerify;

  /// No description provided for @authResend.
  ///
  /// In hi, this message translates to:
  /// **'कोड दोबारा भेजें'**
  String get authResend;

  /// No description provided for @authResendIn.
  ///
  /// In hi, this message translates to:
  /// **'{seconds} सेकंड में दोबारा भेजें'**
  String authResendIn(int seconds);

  /// No description provided for @authChangeNumber.
  ///
  /// In hi, this message translates to:
  /// **'नंबर बदलें'**
  String get authChangeNumber;

  /// No description provided for @authTrySample.
  ///
  /// In hi, this message translates to:
  /// **'नमूना खेत देखें'**
  String get authTrySample;

  /// No description provided for @authSetupOwn.
  ///
  /// In hi, this message translates to:
  /// **'अपना खेत शुरू करें'**
  String get authSetupOwn;

  /// No description provided for @authWelcome.
  ///
  /// In hi, this message translates to:
  /// **'स्वागत है! कैसे शुरू करें?'**
  String get authWelcome;

  /// No description provided for @authErrorInvalidCode.
  ///
  /// In hi, this message translates to:
  /// **'कोड गलत है। दोबारा देखिए।'**
  String get authErrorInvalidCode;

  /// No description provided for @authErrorExpiredCode.
  ///
  /// In hi, this message translates to:
  /// **'कोड की समय सीमा खत्म हो गई। नया कोड मँगाइए।'**
  String get authErrorExpiredCode;

  /// No description provided for @authErrorNetwork.
  ///
  /// In hi, this message translates to:
  /// **'इंटरनेट नहीं चल रहा। थोड़ी देर बाद कोशिश करें।'**
  String get authErrorNetwork;

  /// No description provided for @authErrorTooMany.
  ///
  /// In hi, this message translates to:
  /// **'बहुत ज़्यादा कोशिशें हुईं। थोड़ी देर बाद करें।'**
  String get authErrorTooMany;

  /// No description provided for @authErrorInvalidPhone.
  ///
  /// In hi, this message translates to:
  /// **'यह नंबर सही नहीं है।'**
  String get authErrorInvalidPhone;

  /// No description provided for @authErrorOther.
  ///
  /// In hi, this message translates to:
  /// **'कुछ गड़बड़ हुई। फिर से कोशिश करें।'**
  String get authErrorOther;

  /// No description provided for @dataFeedTitle.
  ///
  /// In hi, this message translates to:
  /// **'आज'**
  String get dataFeedTitle;

  /// No description provided for @dataFeedItem.
  ///
  /// In hi, this message translates to:
  /// **'{kind, select, diagnosis{फसल की जाँच हो गई} briefing{आज की ख़बर तैयार है} entry{नई एंट्री लिखी गई} price_alert{मंडी का भाव बदला} other{नई जानकारी}}'**
  String dataFeedItem(String kind);

  /// No description provided for @dataSeasonProfit.
  ///
  /// In hi, this message translates to:
  /// **'इस सीज़न का मुनाफ़ा'**
  String get dataSeasonProfit;

  /// No description provided for @dataWhereMoneyWent.
  ///
  /// In hi, this message translates to:
  /// **'पैसा कहाँ गया'**
  String get dataWhereMoneyWent;

  /// No description provided for @dataDealerDues.
  ///
  /// In hi, this message translates to:
  /// **'दुकानदार का बकाया'**
  String get dataDealerDues;

  /// No description provided for @dataRecentEntries.
  ///
  /// In hi, this message translates to:
  /// **'हाल की एंट्री'**
  String get dataRecentEntries;

  /// No description provided for @dataNoData.
  ///
  /// In hi, this message translates to:
  /// **'अभी कुछ नहीं है'**
  String get dataNoData;

  /// No description provided for @dataConnecting.
  ///
  /// In hi, this message translates to:
  /// **'जुड़ रहे हैं'**
  String get dataConnecting;

  /// No description provided for @dataOfflineAsOf.
  ///
  /// In hi, this message translates to:
  /// **'इंटरनेट बंद है। {date} तक की जानकारी'**
  String dataOfflineAsOf(String date);

  /// No description provided for @dataOffline.
  ///
  /// In hi, this message translates to:
  /// **'इंटरनेट बंद है। पुरानी जानकारी दिख रही है'**
  String get dataOffline;

  /// No description provided for @dataWorkerNotFound.
  ///
  /// In hi, this message translates to:
  /// **'मज़दूर नहीं मिला'**
  String get dataWorkerNotFound;

  /// No description provided for @pricesToday.
  ///
  /// In hi, this message translates to:
  /// **'आज'**
  String get pricesToday;

  /// No description provided for @prices30d.
  ///
  /// In hi, this message translates to:
  /// **'30 दिन'**
  String get prices30d;

  /// No description provided for @prices90d.
  ///
  /// In hi, this message translates to:
  /// **'90 दिन'**
  String get prices90d;

  /// No description provided for @pricesRanking.
  ///
  /// In hi, this message translates to:
  /// **'मंडी का क्रम'**
  String get pricesRanking;

  /// No description provided for @pricesBestToday.
  ///
  /// In hi, this message translates to:
  /// **'आज सबसे ज़्यादा भाव {mandi} में: {price}'**
  String pricesBestToday(String mandi, String price);

  /// No description provided for @photoTake.
  ///
  /// In hi, this message translates to:
  /// **'फसल की फोटो'**
  String get photoTake;

  /// No description provided for @photoChecking.
  ///
  /// In hi, this message translates to:
  /// **'जाँच रहे हैं…'**
  String get photoChecking;

  /// No description provided for @photoFailed.
  ///
  /// In hi, this message translates to:
  /// **'फोटो नहीं भेज पाए। फिर से कोशिश करें।'**
  String get photoFailed;

  /// No description provided for @kccCall.
  ///
  /// In hi, this message translates to:
  /// **'किसान कॉल सेंटर को फोन करें'**
  String get kccCall;

  /// No description provided for @briefingTellMore.
  ///
  /// In hi, this message translates to:
  /// **'और बताओ'**
  String get briefingTellMore;

  /// No description provided for @briefingPlay.
  ///
  /// In hi, this message translates to:
  /// **'चलाएँ'**
  String get briefingPlay;

  /// No description provided for @briefingPause.
  ///
  /// In hi, this message translates to:
  /// **'रोकें'**
  String get briefingPause;

  /// No description provided for @briefingLoadFailed.
  ///
  /// In hi, this message translates to:
  /// **'ख़बर नहीं मिल पाई। फिर से कोशिश करें।'**
  String get briefingLoadFailed;

  /// No description provided for @briefingNoAudio.
  ///
  /// In hi, this message translates to:
  /// **'आज आवाज़ उपलब्ध नहीं है। नीचे पढ़ लें।'**
  String get briefingNoAudio;

  /// No description provided for @photoPrompt.
  ///
  /// In hi, this message translates to:
  /// **'फसल की फोटो लीजिए'**
  String get photoPrompt;

  /// This language's own name, shown on the language switch
  ///
  /// In hi, this message translates to:
  /// **'हिंदी'**
  String get languageName;

  /// No description provided for @homeGreetingName.
  ///
  /// In hi, this message translates to:
  /// **'नमस्ते, {name}'**
  String homeGreetingName(String name);

  /// No description provided for @homeBriefingListen.
  ///
  /// In hi, this message translates to:
  /// **'आज की बात सुनें'**
  String get homeBriefingListen;

  /// No description provided for @homeBriefingHint.
  ///
  /// In hi, this message translates to:
  /// **'भाव, बकाया और आज का काम'**
  String get homeBriefingHint;

  /// No description provided for @cropName.
  ///
  /// In hi, this message translates to:
  /// **'{crop, select, soybean{सोयाबीन} wheat{गेहूँ} chana{चना} other{{crop}}}'**
  String cropName(String crop);

  /// No description provided for @homeMandiBest.
  ///
  /// In hi, this message translates to:
  /// **'{crop} {price} · {mandi} सबसे ऊपर'**
  String homeMandiBest(String crop, String price, String mandi);

  /// No description provided for @homeMandiAsOf.
  ///
  /// In hi, this message translates to:
  /// **'{date} का भाव'**
  String homeMandiAsOf(String date);

  /// No description provided for @homeMandiAsk.
  ///
  /// In hi, this message translates to:
  /// **'पूछिए: “आज {crop} का भाव?”'**
  String homeMandiAsk(String crop);

  /// No description provided for @homeHisaabProfit.
  ///
  /// In hi, this message translates to:
  /// **'इस सीज़न मुनाफ़ा'**
  String get homeHisaabProfit;

  /// No description provided for @homeHisaabDues.
  ///
  /// In hi, this message translates to:
  /// **'देना बाक़ी'**
  String get homeHisaabDues;

  /// No description provided for @homeHisaabSay.
  ///
  /// In hi, this message translates to:
  /// **'बोलिए: “{name} को 500 एडवांस दिए”'**
  String homeHisaabSay(String name);

  /// No description provided for @homeHisaabSayGeneric.
  ///
  /// In hi, this message translates to:
  /// **'बोलिए: “500 का डीज़ल डलवाया”'**
  String get homeHisaabSayGeneric;

  /// No description provided for @homeCropLine.
  ///
  /// In hi, this message translates to:
  /// **'पत्ते की फ़ोटो खींचिए, बीमारी पहचानिए'**
  String get homeCropLine;

  /// No description provided for @homeCropAsk.
  ///
  /// In hi, this message translates to:
  /// **'बोलिए: “पत्ते पीले हो रहे हैं”'**
  String get homeCropAsk;

  /// No description provided for @homeCropPhoto.
  ///
  /// In hi, this message translates to:
  /// **'फ़ोटो लें'**
  String get homeCropPhoto;

  /// No description provided for @homeTalkCta.
  ///
  /// In hi, this message translates to:
  /// **'बोलने के लिए छुएँ'**
  String get homeTalkCta;

  /// No description provided for @orbYouSaid.
  ///
  /// In hi, this message translates to:
  /// **'आपने कहा'**
  String get orbYouSaid;

  /// No description provided for @appTagline.
  ///
  /// In hi, this message translates to:
  /// **'आप बोलिए, सारथी काम करेगा'**
  String get appTagline;

  /// No description provided for @cropDisclaimer.
  ///
  /// In hi, this message translates to:
  /// **'यह मशीन का अनुमान है। पक्का करने के लिए विशेषज्ञ से बात करें।'**
  String get cropDisclaimer;

  /// No description provided for @cropPhotoHint.
  ///
  /// In hi, this message translates to:
  /// **'बीमार पत्ते को पास से, रोशनी में खींचिए'**
  String get cropPhotoHint;

  /// No description provided for @briefingDaily.
  ///
  /// In hi, this message translates to:
  /// **'रोज़ सुबह 6 बजे नई बात आती है'**
  String get briefingDaily;

  /// No description provided for @homeAccounts.
  ///
  /// In hi, this message translates to:
  /// **'हिसाब-किताब'**
  String get homeAccounts;

  /// No description provided for @homeCropDoctor.
  ///
  /// In hi, this message translates to:
  /// **'फ़सल डॉक्टर'**
  String get homeCropDoctor;

  /// No description provided for @homeMandiBig.
  ///
  /// In hi, this message translates to:
  /// **'{crop} {price}'**
  String homeMandiBig(String crop, String price);

  /// No description provided for @homeMandiSmall.
  ///
  /// In hi, this message translates to:
  /// **'{mandi} सबसे ऊपर · {date}'**
  String homeMandiSmall(String mandi, String date);

  /// No description provided for @homeProfitBig.
  ///
  /// In hi, this message translates to:
  /// **'मुनाफ़ा {amount}'**
  String homeProfitBig(String amount);

  /// No description provided for @homeDuesSmall.
  ///
  /// In hi, this message translates to:
  /// **'देना बाक़ी {amount}'**
  String homeDuesSmall(String amount);

  /// No description provided for @homeCropBig.
  ///
  /// In hi, this message translates to:
  /// **'फ़ोटो से जाँच'**
  String get homeCropBig;

  /// No description provided for @homeCropSmall.
  ///
  /// In hi, this message translates to:
  /// **'बीमार पत्ते की फ़ोटो खींचिए'**
  String get homeCropSmall;

  /// No description provided for @homeTalkLabel.
  ///
  /// In hi, this message translates to:
  /// **'बोलिए'**
  String get homeTalkLabel;

  /// No description provided for @homeTalkExample.
  ///
  /// In hi, this message translates to:
  /// **'जैसे: “आज {crop} का भाव?” · “{worker} को 500 दिए”'**
  String homeTalkExample(String crop, String worker);

  /// No description provided for @homeTalkExampleGeneric.
  ///
  /// In hi, this message translates to:
  /// **'जैसे: “आज का भाव?” · “500 का डीज़ल डलवाया”'**
  String get homeTalkExampleGeneric;

  /// No description provided for @briefingAudioFailed.
  ///
  /// In hi, this message translates to:
  /// **'आवाज़ नहीं चल पाई। नीचे पढ़ लें।'**
  String get briefingAudioFailed;

  /// No description provided for @homeDuesBoth.
  ///
  /// In hi, this message translates to:
  /// **'देना {pay} · लेना {receive}'**
  String homeDuesBoth(String pay, String receive);

  /// No description provided for @hisabTitle.
  ///
  /// In hi, this message translates to:
  /// **'हिसाब-किताब'**
  String get hisabTitle;

  /// No description provided for @hisabBack.
  ///
  /// In hi, this message translates to:
  /// **'वापस'**
  String get hisabBack;

  /// No description provided for @hisabSeason.
  ///
  /// In hi, this message translates to:
  /// **'{season, select, kharif{ख़रीफ़} rabi{रबी} zaid{ज़ायद} other{सीज़न}} {year}'**
  String hisabSeason(String season, String year);

  /// No description provided for @hisabWhoToPay.
  ///
  /// In hi, this message translates to:
  /// **'किसको देना है'**
  String get hisabWhoToPay;

  /// No description provided for @hisabPartyKind.
  ///
  /// In hi, this message translates to:
  /// **'{kind, select, labourer{मज़दूर} dealer{दुकानदार} trader{व्यापारी} landowner{ज़मींदार} other{दूसरा}}'**
  String hisabPartyKind(String kind);

  /// No description provided for @hisabSpeakCta.
  ///
  /// In hi, this message translates to:
  /// **'बोलकर हिसाब लिखिए'**
  String get hisabSpeakCta;

  /// No description provided for @hisabCostBarSemantics.
  ///
  /// In hi, this message translates to:
  /// **'ख़र्च का बँटवारा'**
  String get hisabCostBarSemantics;

  /// No description provided for @cropStartTitle.
  ///
  /// In hi, this message translates to:
  /// **'बीमार पत्ते की फ़ोटो लीजिए'**
  String get cropStartTitle;

  /// No description provided for @cropStartHint.
  ///
  /// In hi, this message translates to:
  /// **'पत्ते को पास से, अच्छी रोशनी में खींचिए। सारथी बीमारी पहचानेगा और उपाय बताएगा।'**
  String get cropStartHint;

  /// No description provided for @cropHowTitle.
  ///
  /// In hi, this message translates to:
  /// **'कैसे काम करता है'**
  String get cropHowTitle;

  /// No description provided for @cropHow1.
  ///
  /// In hi, this message translates to:
  /// **'फ़ोटो लीजिए'**
  String get cropHow1;

  /// No description provided for @cropHow2.
  ///
  /// In hi, this message translates to:
  /// **'सारथी 2–3 सवाल पूछेगा: फ़सल की उम्र, पिछला छिड़काव'**
  String get cropHow2;

  /// No description provided for @cropHow3.
  ///
  /// In hi, this message translates to:
  /// **'बीमारी, उपाय और ज़रूरत हो तो विशेषज्ञ का नंबर'**
  String get cropHow3;

  /// No description provided for @cropKccLine.
  ///
  /// In hi, this message translates to:
  /// **'किसान कॉल सेंटर · 1800-180-1551'**
  String get cropKccLine;

  /// No description provided for @cropYourPhoto.
  ///
  /// In hi, this message translates to:
  /// **'आपकी फ़ोटो'**
  String get cropYourPhoto;

  /// No description provided for @cropMostLikely.
  ///
  /// In hi, this message translates to:
  /// **'सबसे संभावित'**
  String get cropMostLikely;

  /// No description provided for @cropConfChip.
  ///
  /// In hi, this message translates to:
  /// **'{level, select, high{भरोसा: ज़्यादा} medium{भरोसा: मध्यम} other{भरोसा: कम}}'**
  String cropConfChip(String level);

  /// No description provided for @cropWhy.
  ///
  /// In hi, this message translates to:
  /// **'क्यों लगता है'**
  String get cropWhy;

  /// No description provided for @cropSymptom.
  ///
  /// In hi, this message translates to:
  /// **'{code, select, yellow_leaves{पत्ते पीले पड़ रहे हैं} lower_leaves_first{नीचे के पत्ते पहले पीले हुए} other{}}'**
  String cropSymptom(String code);

  /// No description provided for @cropSymptomCount.
  ///
  /// In hi, this message translates to:
  /// **'{count, plural, =1{1 और लक्षण मेल खाया} other{{count} और लक्षण मेल खाए}}'**
  String cropSymptomCount(int count);

  /// No description provided for @cropSecond.
  ///
  /// In hi, this message translates to:
  /// **'दूसरी संभावना: {name} · {level, select, high{ज़्यादा भरोसा} medium{मध्यम भरोसा} other{कम भरोसा}}'**
  String cropSecond(String name, String level);

  /// No description provided for @cropFirstTag.
  ///
  /// In hi, this message translates to:
  /// **'पहले'**
  String get cropFirstTag;

  /// No description provided for @cropMedicineTag.
  ///
  /// In hi, this message translates to:
  /// **'दवा'**
  String get cropMedicineTag;

  /// No description provided for @cropRegNote.
  ///
  /// In hi, this message translates to:
  /// **'सिर्फ़ सरकार में पंजीकृत दवाएँ'**
  String get cropRegNote;

  /// No description provided for @cropExpertLine.
  ///
  /// In hi, this message translates to:
  /// **'विशेषज्ञ से पूछें · {phone}'**
  String cropExpertLine(String phone);

  /// No description provided for @mandiBack.
  ///
  /// In hi, this message translates to:
  /// **'वापस'**
  String get mandiBack;

  /// No description provided for @mandiCropsLabel.
  ///
  /// In hi, this message translates to:
  /// **'फ़सल'**
  String get mandiCropsLabel;

  /// No description provided for @mandiPeriodLabel.
  ///
  /// In hi, this message translates to:
  /// **'अवधि'**
  String get mandiPeriodLabel;

  /// No description provided for @mandiBestLabel.
  ///
  /// In hi, this message translates to:
  /// **'आज सबसे अच्छा · {mandi}'**
  String mandiBestLabel(String mandi);

  /// No description provided for @mandiPerQuintal.
  ///
  /// In hi, this message translates to:
  /// **'प्रति क्विंटल'**
  String get mandiPerQuintal;

  /// No description provided for @mandiHeroNote.
  ///
  /// In hi, this message translates to:
  /// **'{date} का भाव · सिर्फ़ जानकारी, बेचने की सलाह नहीं'**
  String mandiHeroNote(String date);

  /// No description provided for @mandiChartTitle.
  ///
  /// In hi, this message translates to:
  /// **'{mandi} · पिछले दिन'**
  String mandiChartTitle(String mandi);

  /// No description provided for @mandiHighest.
  ///
  /// In hi, this message translates to:
  /// **'सबसे ऊँचा {price}'**
  String mandiHighest(String price);

  /// No description provided for @mandiLowest.
  ///
  /// In hi, this message translates to:
  /// **'सबसे कम {price}'**
  String mandiLowest(String price);

  /// No description provided for @mandiYours.
  ///
  /// In hi, this message translates to:
  /// **'आपकी मंडियाँ आज'**
  String get mandiYours;

  /// No description provided for @mandiRankRow.
  ///
  /// In hi, this message translates to:
  /// **'{n}. {mandi}'**
  String mandiRankRow(String n, String mandi);

  /// No description provided for @mandiAsk.
  ///
  /// In hi, this message translates to:
  /// **'भाव के बारे में पूछिए'**
  String get mandiAsk;

  /// No description provided for @orbYouAreSpeaking.
  ///
  /// In hi, this message translates to:
  /// **'आप बोल रहे हैं'**
  String get orbYouAreSpeaking;

  /// No description provided for @orbHint.
  ///
  /// In hi, this message translates to:
  /// **'भाव, हिसाब या फ़सल — कुछ भी पूछिए'**
  String get orbHint;

  /// No description provided for @orbEndTalk.
  ///
  /// In hi, this message translates to:
  /// **'बात ख़त्म करें'**
  String get orbEndTalk;

  /// No description provided for @orbAskMore.
  ///
  /// In hi, this message translates to:
  /// **'और पूछिए'**
  String get orbAskMore;

  /// No description provided for @orbExampleFor.
  ///
  /// In hi, this message translates to:
  /// **'{agent, select, mandi{जैसे: “देवास में गेहूँ का भाव?”} hisaab{जैसे: “रामू को 500 दिए”} crop{जैसे: “पत्तों पर धब्बे हैं, क्या करूँ?”} other{जैसे: “आज का भाव?” · “500 का डीज़ल डलवाया”}}'**
  String orbExampleFor(String agent);

  /// No description provided for @orbSayItToo.
  ///
  /// In hi, this message translates to:
  /// **'बोलकर भी कह सकते हैं'**
  String get orbSayItToo;

  /// No description provided for @orbConfirmExamples.
  ///
  /// In hi, this message translates to:
  /// **'“हाँ” · “नहीं” · “नहीं, 400 लिखो”'**
  String get orbConfirmExamples;

  /// No description provided for @orbAgentChip.
  ///
  /// In hi, this message translates to:
  /// **'{agent, select, mandi{मंडी भाव} hisaab{हिसाब-किताब} crop{फ़सल डॉक्टर} other{सारथी}}'**
  String orbAgentChip(String agent);

  /// No description provided for @cardConfirmTitle.
  ///
  /// In hi, this message translates to:
  /// **'पक्का करें'**
  String get cardConfirmTitle;

  /// No description provided for @cardNotSavedYet.
  ///
  /// In hi, this message translates to:
  /// **'अभी सेव नहीं हुआ'**
  String get cardNotSavedYet;

  /// No description provided for @cardWho.
  ///
  /// In hi, this message translates to:
  /// **'किसको'**
  String get cardWho;

  /// No description provided for @cardWhat.
  ///
  /// In hi, this message translates to:
  /// **'क्या'**
  String get cardWhat;

  /// No description provided for @cardWhen.
  ///
  /// In hi, this message translates to:
  /// **'कब'**
  String get cardWhen;

  /// No description provided for @cardToday.
  ///
  /// In hi, this message translates to:
  /// **'आज'**
  String get cardToday;

  /// No description provided for @cardYesterday.
  ///
  /// In hi, this message translates to:
  /// **'कल'**
  String get cardYesterday;

  /// No description provided for @cardConfirmYes.
  ///
  /// In hi, this message translates to:
  /// **'हाँ, सही है'**
  String get cardConfirmYes;

  /// No description provided for @cardNo.
  ///
  /// In hi, this message translates to:
  /// **'नहीं'**
  String get cardNo;

  /// No description provided for @cardPriceTitle.
  ///
  /// In hi, this message translates to:
  /// **'{crop} · आज का भाव'**
  String cardPriceTitle(String crop);

  /// No description provided for @cardPriceSubtitle.
  ///
  /// In hi, this message translates to:
  /// **'{date} · ₹/क्विंटल'**
  String cardPriceSubtitle(String date);

  /// No description provided for @cardTopMandi.
  ///
  /// In hi, this message translates to:
  /// **'सबसे ऊपर'**
  String get cardTopMandi;

  /// No description provided for @cardSpeakAgain.
  ///
  /// In hi, this message translates to:
  /// **'फिर सुनाओ'**
  String get cardSpeakAgain;

  /// No description provided for @cardFullPrices.
  ///
  /// In hi, this message translates to:
  /// **'पूरा भाव देखें'**
  String get cardFullPrices;

  /// No description provided for @orbAgentSpeaking.
  ///
  /// In hi, this message translates to:
  /// **'{agent} · बोल रहा है'**
  String orbAgentSpeaking(String agent);

  /// No description provided for @orbAgentAsking.
  ///
  /// In hi, this message translates to:
  /// **'{agent} · पूछ रहा है'**
  String orbAgentAsking(String agent);

  /// No description provided for @orbPause.
  ///
  /// In hi, this message translates to:
  /// **'रोकें'**
  String get orbPause;

  /// No description provided for @orbResume.
  ///
  /// In hi, this message translates to:
  /// **'बोलें'**
  String get orbResume;

  /// No description provided for @orbPaused.
  ///
  /// In hi, this message translates to:
  /// **'रुका हुआ है'**
  String get orbPaused;

  /// No description provided for @orbPhotoShort.
  ///
  /// In hi, this message translates to:
  /// **'फ़ोटो'**
  String get orbPhotoShort;

  /// No description provided for @orbOffline.
  ///
  /// In hi, this message translates to:
  /// **'नेटवर्क नहीं है'**
  String get orbOffline;

  /// No description provided for @mandiTapHint.
  ///
  /// In hi, this message translates to:
  /// **'ग्राफ़ देखने के लिए मंडी चुनें'**
  String get mandiTapHint;

  /// No description provided for @mandiOnChart.
  ///
  /// In hi, this message translates to:
  /// **'ग्राफ़ में'**
  String get mandiOnChart;

  /// No description provided for @orbSpeakPlaceholder.
  ///
  /// In hi, this message translates to:
  /// **'बोलिए…'**
  String get orbSpeakPlaceholder;

  /// No description provided for @photoSending.
  ///
  /// In hi, this message translates to:
  /// **'फ़ोटो भेज रहे हैं…'**
  String get photoSending;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'hi'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'hi':
      return AppLocalizationsHi();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

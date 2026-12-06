// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Sarathi';

  @override
  String get homeGreeting => 'Namaste';

  @override
  String get homeTalk => 'Talk';

  @override
  String get homeFarmBooks => 'Farm books';

  @override
  String get homePrices => 'Mandi prices';

  @override
  String get homeDiagnosis => 'Crop check';

  @override
  String get homeBriefing => 'Today\'s briefing';

  @override
  String get orbTitle => 'Sarathi is listening';

  @override
  String get farmBooksTitle => 'Farm books';

  @override
  String get priceAnalysisTitle => 'Mandi prices';

  @override
  String get diagnosisTitle => 'Crop check';

  @override
  String get briefingTitle => 'Today\'s briefing';

  @override
  String get placeholderComingSoon => 'Coming soon';

  @override
  String get languageToggle => 'Change language';

  @override
  String get cardSpeak => 'Read aloud';

  @override
  String cardAsOf(String date) {
    return 'As of $date';
  }

  @override
  String get cardStale => 'Old price';

  @override
  String get cardConfirm => 'Yes, correct';

  @override
  String get cardCancel => 'Cancel';

  @override
  String get cardEdit => 'Change';

  @override
  String get cardUndo => 'Undo';

  @override
  String get cardSaved => 'Saved';

  @override
  String get cardCancelled => 'Entry cancelled';

  @override
  String get cardVoided => 'Entry removed';

  @override
  String get cardMissing => 'Some details are missing';

  @override
  String get cardTotal => 'Total';

  @override
  String get cardBalance => 'Balance due';

  @override
  String get cardEarned => 'Earned';

  @override
  String get cardPaid => 'Paid';

  @override
  String get cardSales => 'Sales';

  @override
  String get cardCosts => 'Costs';

  @override
  String get cardProfit => 'Profit';

  @override
  String get cardDuesToPay => 'To pay';

  @override
  String get cardDuesToReceive => 'To receive';

  @override
  String cardMonthTotals(String month) {
    return 'Totals for $month';
  }

  @override
  String cardPricePerQuintal(String price) {
    return '$price per quintal';
  }

  @override
  String cardPriceRange(String min, String max) {
    return '$min to $max';
  }

  @override
  String cardChangeUp(String amount) {
    return '$amount up';
  }

  @override
  String cardChangeDown(String amount) {
    return '$amount down';
  }

  @override
  String cardTrend(num days, num pct, String direction) {
    String _temp0 = intl.Intl.selectLogic(direction, {
      'up': 'up',
      'down': 'down',
      'other': 'flat',
    });
    return '$pct% $_temp0 in $days days';
  }

  @override
  String get cardHigh => 'Highest';

  @override
  String get cardLow => 'Lowest';

  @override
  String get cardBestMandi => 'Best';

  @override
  String cardGapBelow(String amount) {
    return '$amount less';
  }

  @override
  String get cardPickOne => 'Pick one';

  @override
  String get cardLikelyProblem => 'Likely problem';

  @override
  String cardConfidence(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'high': 'Likely',
      'medium': 'Possible',
      'other': 'Unlikely',
    });
    return '$_temp0';
  }

  @override
  String get cardRemedyActions => 'What to do';

  @override
  String get cardDose => 'Dose';

  @override
  String get cardPpe => 'Protection';

  @override
  String cardPhi(num days) {
    return 'At least $days days before harvest';
  }

  @override
  String get cardOrganic => 'Organic options';

  @override
  String get cardWatchFor => 'Watch for';

  @override
  String get cardEscalateTitle => 'Talk to an expert';

  @override
  String cardCall(String name) {
    return 'Call $name';
  }

  @override
  String get cardRoundupTitle => 'Today\'s round-up';

  @override
  String cardBriefingTitle(String date) {
    return 'Briefing for $date';
  }

  @override
  String get cardDues => 'Dues';

  @override
  String get cardTodos => 'To do';

  @override
  String cardTodo(String code, String plot) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'send_plot_photo': 'Send a photo of $plot',
      'other': 'Task pending',
    });
    return '$_temp0';
  }

  @override
  String cardNotice(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'crop_advice': 'This advice is general. Read the label before spraying.',
      'other': 'Please note',
    });
    return '$_temp0';
  }

  @override
  String get cardProfileTitle => 'Your details';

  @override
  String get cardWorkers => 'Workers';

  @override
  String get cardCrops => 'Crops';

  @override
  String get cardMandis => 'Mandis';

  @override
  String cardAcres(num acres) {
    return '$acres acres';
  }

  @override
  String cardKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'labour_payment': 'Wages paid',
      'labour_advance': 'Advance',
      'work_day': 'Work day',
      'piece_work': 'Piece work',
      'input_purchase': 'Purchase',
      'udhaar_repayment': 'Credit repaid',
      'sale': 'Sale',
      'other_expense': 'Other expense',
      'other_income': 'Other income',
      'worker_terms': 'Worker terms',
      'other': 'Entry',
    });
    return '$_temp0';
  }

  @override
  String cardCategory(String category) {
    String _temp0 = intl.Intl.selectLogic(category, {
      'labour': 'Labour',
      'fertiliser': 'Fertiliser',
      'seed': 'Seed',
      'spray': 'Spray',
      'diesel': 'Diesel',
      'equipment_rent': 'Equipment rent',
      'peshgi': 'Advance',
      'other': 'Other',
    });
    return '$_temp0';
  }

  @override
  String get cardVoidedTag => 'Removed';

  @override
  String get orbTapToTalk => 'Tap to talk';

  @override
  String get orbConnecting => 'Connecting…';

  @override
  String get orbListening => 'Listening';

  @override
  String get orbSpeaking => 'Sarathi is speaking';

  @override
  String get orbReconnecting => 'Reconnecting…';

  @override
  String get orbDegraded =>
      'Network trouble. Please use the buttons or try again.';

  @override
  String get orbRetry => 'Try again';

  @override
  String get orbEnd => 'Close';

  @override
  String get orbHoldToTalk => 'Hold to talk';

  @override
  String get orbHoldToTalkMode => 'Hold-to-talk mode';

  @override
  String get orbMicDenied => 'Microphone permission needed';

  @override
  String get orbCutOff => '(cut off)';

  @override
  String orbAgentWorking(String agent) {
    return '$agent is working';
  }

  @override
  String get agentMandi => 'Mandi';

  @override
  String get agentHisaab => 'Hisaab';

  @override
  String get agentCrop => 'Crop doctor';

  @override
  String get agentSarathi => 'Sarathi';

  @override
  String get authPrompt => 'Tell me your mobile number';

  @override
  String get authPhoneLabel => 'Mobile number';

  @override
  String get authSendCode => 'Send code';

  @override
  String authCodeSent(String phone) {
    return 'Code sent to $phone';
  }

  @override
  String get authCodeLabel => '6-digit code';

  @override
  String get authVerify => 'Verify';

  @override
  String get authResend => 'Resend code';

  @override
  String authResendIn(int seconds) {
    return 'Resend in $seconds s';
  }

  @override
  String get authChangeNumber => 'Change number';

  @override
  String get authTrySample => 'Try the sample farm';

  @override
  String get authSetupOwn => 'Set up my farm';

  @override
  String get authWelcome => 'Welcome! How would you like to start?';

  @override
  String get authErrorInvalidCode => 'That code is wrong. Please check it.';

  @override
  String get authErrorExpiredCode => 'The code has expired. Request a new one.';

  @override
  String get authErrorNetwork => 'No internet. Please try again shortly.';

  @override
  String get authErrorTooMany => 'Too many attempts. Please wait a while.';

  @override
  String get authErrorInvalidPhone => 'That number doesn\'t look right.';

  @override
  String get authErrorOther => 'Something went wrong. Please try again.';

  @override
  String get dataFeedTitle => 'Today';

  @override
  String dataFeedItem(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'diagnosis': 'Crop check done',
      'briefing': 'Today\'s briefing is ready',
      'entry': 'New entry saved',
      'price_alert': 'Mandi price changed',
      'other': 'Update',
    });
    return '$_temp0';
  }

  @override
  String get dataSeasonProfit => 'Profit this season';

  @override
  String get dataWhereMoneyWent => 'Where the money went';

  @override
  String get dataDealerDues => 'Dealer dues';

  @override
  String get dataRecentEntries => 'Recent entries';

  @override
  String get dataNoData => 'Nothing here yet';

  @override
  String get dataConnecting => 'Connecting';

  @override
  String dataOfflineAsOf(String date) {
    return 'Offline. Showing data from $date';
  }

  @override
  String get dataOffline => 'Offline. Showing saved data';

  @override
  String get dataWorkerNotFound => 'Worker not found';

  @override
  String get pricesToday => 'Today';

  @override
  String get prices30d => '30 days';

  @override
  String get prices90d => '90 days';

  @override
  String get pricesRanking => 'Mandi ranking';

  @override
  String pricesBestToday(String mandi, String price) {
    return '$mandi pays the most today: $price';
  }

  @override
  String get photoTake => 'Photo of crop';

  @override
  String get photoChecking => 'Checking…';

  @override
  String get photoFailed => 'Could not send the photo. Please try again.';

  @override
  String get kccCall => 'Call Kisan Call Centre';

  @override
  String get briefingTellMore => 'Tell me more';

  @override
  String get briefingPlay => 'Play';

  @override
  String get briefingPause => 'Pause';

  @override
  String get briefingLoadFailed =>
      'Could not load the briefing. Please try again.';

  @override
  String get briefingNoAudio =>
      'Audio is not available today. Please read below.';

  @override
  String get photoPrompt => 'Take a photo of the crop';

  @override
  String get languageName => 'English';

  @override
  String homeGreetingName(String name) {
    return 'Namaste, $name';
  }

  @override
  String get homeBriefingListen => 'Listen to today\'s briefing';

  @override
  String get homeBriefingHint => 'Prices, dues and today\'s tasks';

  @override
  String cropName(String crop) {
    String _temp0 = intl.Intl.selectLogic(crop, {
      'soybean': 'Soybean',
      'wheat': 'Wheat',
      'chana': 'Chana',
      'other': '$crop',
    });
    return '$_temp0';
  }

  @override
  String homeMandiBest(String crop, String price, String mandi) {
    return '$crop $price · best at $mandi';
  }

  @override
  String homeMandiAsOf(String date) {
    return 'Price of $date';
  }

  @override
  String homeMandiAsk(String crop) {
    return 'Ask: “What\'s the $crop price today?”';
  }

  @override
  String get homeHisaabProfit => 'Profit this season';

  @override
  String get homeHisaabDues => 'Still to pay';

  @override
  String homeHisaabSay(String name) {
    return 'Say: “Gave $name 500 advance”';
  }

  @override
  String get homeHisaabSayGeneric => 'Say: “Bought diesel for 500”';

  @override
  String get homeCropLine => 'Take a leaf photo to spot disease';

  @override
  String get homeCropAsk => 'Say: “The leaves are turning yellow”';

  @override
  String get homeCropPhoto => 'Take photo';

  @override
  String get homeTalkCta => 'Tap to talk';

  @override
  String get orbYouSaid => 'You said';

  @override
  String get appTagline => 'You talk. Sarathi does the work.';

  @override
  String get cropDisclaimer =>
      'This is a machine estimate. Talk to an expert to be sure.';

  @override
  String get cropPhotoHint => 'Take the sick leaf up close, in good light';

  @override
  String get briefingDaily => 'A new briefing arrives every morning at 6';

  @override
  String get homeAccounts => 'Farm accounts';

  @override
  String get homeCropDoctor => 'Crop doctor';

  @override
  String homeMandiBig(String crop, String price) {
    return '$crop $price';
  }

  @override
  String homeMandiSmall(String mandi, String date) {
    return 'Best at $mandi · $date';
  }

  @override
  String homeProfitBig(String amount) {
    return 'Profit $amount';
  }

  @override
  String homeDuesSmall(String amount) {
    return 'To pay $amount';
  }

  @override
  String get homeCropBig => 'Check by photo';

  @override
  String get homeCropSmall => 'Take a photo of a sick leaf';

  @override
  String get homeTalkLabel => 'Speak';

  @override
  String homeTalkExample(String crop, String worker) {
    return 'e.g. “$crop price today?” · “Paid $worker 500”';
  }

  @override
  String get homeTalkExampleGeneric =>
      'e.g. “Today’s price?” · “Bought diesel for 500”';

  @override
  String get briefingAudioFailed =>
      'Could not play the audio. Please read below.';

  @override
  String homeDuesBoth(String pay, String receive) {
    return 'To pay $pay · To get $receive';
  }

  @override
  String get hisabTitle => 'Farm books';

  @override
  String get hisabBack => 'Back';

  @override
  String hisabSeason(String season, String year) {
    String _temp0 = intl.Intl.selectLogic(season, {
      'kharif': 'Kharif',
      'rabi': 'Rabi',
      'zaid': 'Zaid',
      'other': 'Season',
    });
    return '$_temp0 $year';
  }

  @override
  String get hisabWhoToPay => 'Who to pay';

  @override
  String hisabPartyKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'labourer': 'Worker',
      'dealer': 'Dealer',
      'trader': 'Trader',
      'landowner': 'Landowner',
      'other': 'Other',
    });
    return '$_temp0';
  }

  @override
  String get hisabSpeakCta => 'Speak to log an entry';

  @override
  String get hisabCostBarSemantics => 'Cost breakdown';

  @override
  String get cropStartTitle => 'Take a photo of the sick leaf';

  @override
  String get cropStartHint =>
      'Shoot the leaf up close, in good light. Sarathi will identify the disease and suggest a remedy.';

  @override
  String get cropHowTitle => 'How it works';

  @override
  String get cropHow1 => 'Take a photo';

  @override
  String get cropHow2 => 'Sarathi asks 2–3 questions: crop age, last spray';

  @override
  String get cropHow3 =>
      'The disease, the remedy and, if needed, an expert\'s number';

  @override
  String get cropKccLine => 'Kisan Call Centre · 1800-180-1551';

  @override
  String get cropYourPhoto => 'Your photo';

  @override
  String get cropMostLikely => 'Most likely';

  @override
  String cropConfChip(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'high': 'Confidence: high',
      'medium': 'Confidence: medium',
      'other': 'Confidence: low',
    });
    return '$_temp0';
  }

  @override
  String get cropWhy => 'Why we think so';

  @override
  String cropSymptom(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'yellow_leaves': 'Leaves are turning yellow',
      'lower_leaves_first': 'Lower leaves yellowed first',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String cropSymptomCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count more symptoms matched',
      one: '1 more symptom matched',
    );
    return '$_temp0';
  }

  @override
  String cropSecond(String name, String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'high': 'high confidence',
      'medium': 'medium confidence',
      'other': 'low confidence',
    });
    return 'Second possibility: $name · $_temp0';
  }

  @override
  String get cropFirstTag => 'First';

  @override
  String get cropMedicineTag => 'Medicine';

  @override
  String get cropRegNote => 'Only government-registered medicines';

  @override
  String cropExpertLine(String phone) {
    return 'Ask an expert · $phone';
  }

  @override
  String get mandiBack => 'Back';

  @override
  String get mandiCropsLabel => 'Crop';

  @override
  String get mandiPeriodLabel => 'Period';

  @override
  String mandiBestLabel(String mandi) {
    return 'Best today · $mandi';
  }

  @override
  String get mandiPerQuintal => 'per quintal';

  @override
  String mandiHeroNote(String date) {
    return 'Price of $date · information only, not advice to sell';
  }

  @override
  String mandiChartTitle(String mandi) {
    return '$mandi · past days';
  }

  @override
  String mandiHighest(String price) {
    return 'Highest $price';
  }

  @override
  String mandiLowest(String price) {
    return 'Lowest $price';
  }

  @override
  String get mandiYours => 'Your mandis today';

  @override
  String mandiRankRow(String n, String mandi) {
    return '$n. $mandi';
  }

  @override
  String get mandiAsk => 'Ask about prices';

  @override
  String get orbYouAreSpeaking => 'You are speaking';

  @override
  String get orbHint => 'Ask about prices, accounts or crops';

  @override
  String get orbEndTalk => 'End conversation';

  @override
  String get orbAskMore => 'Ask more';

  @override
  String orbExampleFor(String agent) {
    String _temp0 = intl.Intl.selectLogic(agent, {
      'mandi': 'e.g. “Wheat price in Dewas?”',
      'hisaab': 'e.g. “Gave Ramu 500”',
      'crop': 'e.g. “Spots on the leaves, what to do?”',
      'other': 'e.g. “Today’s price?” · “Bought diesel for 500”',
    });
    return '$_temp0';
  }

  @override
  String get orbSayItToo => 'You can also say it';

  @override
  String get orbConfirmExamples => '“Yes” · “No” · “No, write 400”';

  @override
  String orbAgentChip(String agent) {
    String _temp0 = intl.Intl.selectLogic(agent, {
      'mandi': 'Mandi prices',
      'hisaab': 'Accounts',
      'crop': 'Crop doctor',
      'other': 'Sarathi',
    });
    return '$_temp0';
  }

  @override
  String get cardConfirmTitle => 'Please confirm';

  @override
  String get cardNotSavedYet => 'Not saved yet';

  @override
  String get cardWho => 'Who';

  @override
  String get cardWhat => 'What';

  @override
  String get cardWhen => 'When';

  @override
  String get cardToday => 'Today';

  @override
  String get cardYesterday => 'Yesterday';

  @override
  String get cardConfirmYes => 'Yes, that is right';

  @override
  String get cardNo => 'No';

  @override
  String cardPriceTitle(String crop) {
    return '$crop · today’s price';
  }

  @override
  String cardPriceSubtitle(String date) {
    return '$date · ₹/quintal';
  }

  @override
  String get cardTopMandi => 'Highest';

  @override
  String get cardSpeakAgain => 'Read again';

  @override
  String get cardFullPrices => 'See all prices';

  @override
  String orbAgentSpeaking(String agent) {
    return '$agent · speaking';
  }

  @override
  String orbAgentAsking(String agent) {
    return '$agent · asking';
  }

  @override
  String get orbPause => 'Pause';

  @override
  String get orbResume => 'Speak';

  @override
  String get orbPaused => 'Paused';

  @override
  String get orbPhotoShort => 'Photo';

  @override
  String get orbOffline => 'No network';

  @override
  String get mandiTapHint => 'Tap a mandi to see its chart';

  @override
  String get mandiOnChart => 'On chart';

  @override
  String get orbSpeakPlaceholder => 'Speak…';

  @override
  String get photoSending => 'Sending photo…';
}

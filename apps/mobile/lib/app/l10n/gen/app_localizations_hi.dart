// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hindi (`hi`).
class AppLocalizationsHi extends AppLocalizations {
  AppLocalizationsHi([String locale = 'hi']) : super(locale);

  @override
  String get appName => 'सारथी';

  @override
  String get homeGreeting => 'नमस्ते';

  @override
  String get homeTalk => 'बात करें';

  @override
  String get homeFarmBooks => 'खेत का हिसाब';

  @override
  String get homePrices => 'मंडी भाव';

  @override
  String get homeDiagnosis => 'फसल की जाँच';

  @override
  String get homeBriefing => 'आज की ख़बर';

  @override
  String get orbTitle => 'सारथी सुन रहा है';

  @override
  String get farmBooksTitle => 'खेत का हिसाब';

  @override
  String get priceAnalysisTitle => 'मंडी भाव';

  @override
  String get diagnosisTitle => 'फसल की जाँच';

  @override
  String get briefingTitle => 'आज की ख़बर';

  @override
  String get placeholderComingSoon => 'जल्द आ रहा है';

  @override
  String get languageToggle => 'भाषा बदलें';

  @override
  String get cardSpeak => 'सुनाओ';

  @override
  String cardAsOf(String date) {
    return '$date तक की जानकारी';
  }

  @override
  String get cardStale => 'पुराना भाव';

  @override
  String get cardConfirm => 'सही है';

  @override
  String get cardCancel => 'रद्द करो';

  @override
  String get cardEdit => 'बदलो';

  @override
  String get cardUndo => 'वापस लो';

  @override
  String get cardSaved => 'लिख दिया';

  @override
  String get cardCancelled => 'एंट्री रद्द हुई';

  @override
  String get cardVoided => 'एंट्री हटा दी';

  @override
  String get cardMissing => 'कुछ जानकारी बाकी है';

  @override
  String get cardTotal => 'कुल';

  @override
  String get cardBalance => 'बाकी';

  @override
  String get cardEarned => 'कमाया';

  @override
  String get cardPaid => 'दिया';

  @override
  String get cardSales => 'बिक्री';

  @override
  String get cardCosts => 'खर्चा';

  @override
  String get cardProfit => 'फ़ायदा';

  @override
  String get cardDuesToPay => 'देना है';

  @override
  String get cardDuesToReceive => 'लेना है';

  @override
  String cardMonthTotals(String month) {
    return '$month का हिसाब';
  }

  @override
  String cardPricePerQuintal(String price) {
    return '$price क्विंटल';
  }

  @override
  String cardPriceRange(String min, String max) {
    return '$min से $max';
  }

  @override
  String cardChangeUp(String amount) {
    return '$amount ऊपर';
  }

  @override
  String cardChangeDown(String amount) {
    return '$amount नीचे';
  }

  @override
  String cardTrend(num days, num pct, String direction) {
    String _temp0 = intl.Intl.selectLogic(direction, {
      'up': 'ऊपर',
      'down': 'नीचे',
      'other': 'बराबर',
    });
    return '$days दिन में $pct% $_temp0';
  }

  @override
  String get cardHigh => 'सबसे ऊँचा';

  @override
  String get cardLow => 'सबसे नीचा';

  @override
  String get cardBestMandi => 'सबसे अच्छी';

  @override
  String cardGapBelow(String amount) {
    return '$amount कम';
  }

  @override
  String get cardPickOne => 'एक चुनें';

  @override
  String get cardLikelyProblem => 'संभावित समस्या';

  @override
  String cardConfidence(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'high': 'पक्की',
      'medium': 'शायद',
      'other': 'कम संभावना',
    });
    return '$_temp0';
  }

  @override
  String get cardRemedyActions => 'क्या करें';

  @override
  String get cardDose => 'मात्रा';

  @override
  String get cardPpe => 'सुरक्षा';

  @override
  String cardPhi(num days) {
    return 'कटाई से कम से कम $days दिन पहले';
  }

  @override
  String get cardOrganic => 'जैविक उपाय';

  @override
  String get cardWatchFor => 'ध्यान रखें';

  @override
  String get cardEscalateTitle => 'विशेषज्ञ से बात करें';

  @override
  String cardCall(String name) {
    return '$name को फ़ोन करें';
  }

  @override
  String get cardRoundupTitle => 'आज का सार';

  @override
  String cardBriefingTitle(String date) {
    return '$date की ख़बर';
  }

  @override
  String get cardDues => 'बाकी रकम';

  @override
  String get cardTodos => 'आज के काम';

  @override
  String cardTodo(String code, String plot) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'send_plot_photo': '$plot की फोटो भेजें',
      'other': 'काम बाकी है',
    });
    return '$_temp0';
  }

  @override
  String cardNotice(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'crop_advice': 'यह सलाह सामान्य है। दवा डालने से पहले लेबल पढ़ें।',
      'other': 'ध्यान दें',
    });
    return '$_temp0';
  }

  @override
  String get cardProfileTitle => 'आपकी जानकारी';

  @override
  String get cardWorkers => 'मज़दूर';

  @override
  String get cardCrops => 'फसल';

  @override
  String get cardMandis => 'मंडी';

  @override
  String cardAcres(num acres) {
    return '$acres एकड़';
  }

  @override
  String cardKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'labour_payment': 'मज़दूरी दी',
      'labour_advance': 'पेशगी',
      'work_day': 'काम का दिन',
      'piece_work': 'ठेके का काम',
      'input_purchase': 'सामान खरीदा',
      'udhaar_repayment': 'उधार चुकाया',
      'sale': 'बिक्री',
      'other_expense': 'दूसरा खर्चा',
      'other_income': 'दूसरी कमाई',
      'worker_terms': 'मज़दूर की शर्तें',
      'other': 'एंट्री',
    });
    return '$_temp0';
  }

  @override
  String cardCategory(String category) {
    String _temp0 = intl.Intl.selectLogic(category, {
      'labour': 'मज़दूरी',
      'fertiliser': 'खाद',
      'seed': 'बीज',
      'spray': 'दवा',
      'diesel': 'डीज़ल',
      'equipment_rent': 'मशीन किराया',
      'peshgi': 'पेशगी',
      'other': 'दूसरा',
    });
    return '$_temp0';
  }

  @override
  String get cardVoidedTag => 'हटाई गई';

  @override
  String get orbTapToTalk => 'बोलने के लिए छुएँ';

  @override
  String get orbConnecting => 'जुड़ रहा है…';

  @override
  String get orbListening => 'सुन रहा हूँ';

  @override
  String get orbSpeaking => 'सारथी बोल रहा है';

  @override
  String get orbReconnecting => 'फिर से जुड़ रहा है…';

  @override
  String get orbDegraded =>
      'नेटवर्क में दिक्कत है। कृपया बटन से काम करें या दोबारा कोशिश करें।';

  @override
  String get orbRetry => 'दोबारा कोशिश करें';

  @override
  String get orbEnd => 'बंद करें';

  @override
  String get orbHoldToTalk => 'दबाकर बोलें';

  @override
  String get orbHoldToTalkMode => 'दबाकर बोलने का तरीका';

  @override
  String get orbMicDenied => 'माइक की अनुमति चाहिए';

  @override
  String get orbCutOff => '(बीच में रोका)';

  @override
  String orbAgentWorking(String agent) {
    return '$agent काम कर रहा है';
  }

  @override
  String get agentMandi => 'मंडी';

  @override
  String get agentHisaab => 'हिसाब';

  @override
  String get agentCrop => 'फसल डॉक्टर';

  @override
  String get agentSarathi => 'सारथी';

  @override
  String get authPrompt => 'अपना मोबाइल नंबर बताइए';

  @override
  String get authPhoneLabel => 'मोबाइल नंबर';

  @override
  String get authSendCode => 'कोड भेजें';

  @override
  String authCodeSent(String phone) {
    return '$phone पर कोड भेजा गया';
  }

  @override
  String get authCodeLabel => '6 अंकों का कोड';

  @override
  String get authVerify => 'पक्का करें';

  @override
  String get authResend => 'कोड दोबारा भेजें';

  @override
  String authResendIn(int seconds) {
    return '$seconds सेकंड में दोबारा भेजें';
  }

  @override
  String get authChangeNumber => 'नंबर बदलें';

  @override
  String get authTrySample => 'नमूना खेत देखें';

  @override
  String get authSetupOwn => 'अपना खेत शुरू करें';

  @override
  String get authWelcome => 'स्वागत है! कैसे शुरू करें?';

  @override
  String get authErrorInvalidCode => 'कोड गलत है। दोबारा देखिए।';

  @override
  String get authErrorExpiredCode =>
      'कोड की समय सीमा खत्म हो गई। नया कोड मँगाइए।';

  @override
  String get authErrorNetwork =>
      'इंटरनेट नहीं चल रहा। थोड़ी देर बाद कोशिश करें।';

  @override
  String get authErrorTooMany =>
      'बहुत ज़्यादा कोशिशें हुईं। थोड़ी देर बाद करें।';

  @override
  String get authErrorInvalidPhone => 'यह नंबर सही नहीं है।';

  @override
  String get authErrorOther => 'कुछ गड़बड़ हुई। फिर से कोशिश करें।';

  @override
  String get dataFeedTitle => 'आज';

  @override
  String dataFeedItem(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'diagnosis': 'फसल की जाँच हो गई',
      'briefing': 'आज की ख़बर तैयार है',
      'entry': 'नई एंट्री लिखी गई',
      'price_alert': 'मंडी का भाव बदला',
      'other': 'नई जानकारी',
    });
    return '$_temp0';
  }

  @override
  String get dataSeasonProfit => 'इस सीज़न का मुनाफ़ा';

  @override
  String get dataWhereMoneyWent => 'पैसा कहाँ गया';

  @override
  String get dataDealerDues => 'दुकानदार का बकाया';

  @override
  String get dataRecentEntries => 'हाल की एंट्री';

  @override
  String get dataNoData => 'अभी कुछ नहीं है';

  @override
  String get dataConnecting => 'जुड़ रहे हैं';

  @override
  String dataOfflineAsOf(String date) {
    return 'इंटरनेट बंद है। $date तक की जानकारी';
  }

  @override
  String get dataOffline => 'इंटरनेट बंद है। पुरानी जानकारी दिख रही है';

  @override
  String get dataWorkerNotFound => 'मज़दूर नहीं मिला';

  @override
  String get pricesToday => 'आज';

  @override
  String get prices30d => '30 दिन';

  @override
  String get prices90d => '90 दिन';

  @override
  String get pricesRanking => 'मंडी का क्रम';

  @override
  String pricesBestToday(String mandi, String price) {
    return 'आज सबसे ज़्यादा भाव $mandi में: $price';
  }

  @override
  String get photoTake => 'फसल की फोटो';

  @override
  String get photoChecking => 'जाँच रहे हैं…';

  @override
  String get photoFailed => 'फोटो नहीं भेज पाए। फिर से कोशिश करें।';

  @override
  String get kccCall => 'किसान कॉल सेंटर को फोन करें';

  @override
  String get briefingTellMore => 'और बताओ';

  @override
  String get briefingPlay => 'चलाएँ';

  @override
  String get briefingPause => 'रोकें';

  @override
  String get briefingLoadFailed => 'ख़बर नहीं मिल पाई। फिर से कोशिश करें।';

  @override
  String get briefingNoAudio => 'आज आवाज़ उपलब्ध नहीं है। नीचे पढ़ लें।';

  @override
  String get photoPrompt => 'फसल की फोटो लीजिए';

  @override
  String get languageName => 'हिंदी';

  @override
  String homeGreetingName(String name) {
    return 'नमस्ते, $name';
  }

  @override
  String get homeBriefingListen => 'आज की बात सुनें';

  @override
  String get homeBriefingHint => 'भाव, बकाया और आज का काम';

  @override
  String cropName(String crop) {
    String _temp0 = intl.Intl.selectLogic(crop, {
      'soybean': 'सोयाबीन',
      'wheat': 'गेहूँ',
      'chana': 'चना',
      'other': '$crop',
    });
    return '$_temp0';
  }

  @override
  String homeMandiBest(String crop, String price, String mandi) {
    return '$crop $price · $mandi सबसे ऊपर';
  }

  @override
  String homeMandiAsOf(String date) {
    return '$date का भाव';
  }

  @override
  String homeMandiAsk(String crop) {
    return 'पूछिए: “आज $crop का भाव?”';
  }

  @override
  String get homeHisaabProfit => 'इस सीज़न मुनाफ़ा';

  @override
  String get homeHisaabDues => 'देना बाक़ी';

  @override
  String homeHisaabSay(String name) {
    return 'बोलिए: “$name को 500 एडवांस दिए”';
  }

  @override
  String get homeHisaabSayGeneric => 'बोलिए: “500 का डीज़ल डलवाया”';

  @override
  String get homeCropLine => 'पत्ते की फ़ोटो खींचिए, बीमारी पहचानिए';

  @override
  String get homeCropAsk => 'बोलिए: “पत्ते पीले हो रहे हैं”';

  @override
  String get homeCropPhoto => 'फ़ोटो लें';

  @override
  String get homeTalkCta => 'बोलने के लिए छुएँ';

  @override
  String get orbYouSaid => 'आपने कहा';

  @override
  String get appTagline => 'आप बोलिए, सारथी काम करेगा';

  @override
  String get cropDisclaimer =>
      'यह मशीन का अनुमान है। पक्का करने के लिए विशेषज्ञ से बात करें।';

  @override
  String get cropPhotoHint => 'बीमार पत्ते को पास से, रोशनी में खींचिए';

  @override
  String get briefingDaily => 'रोज़ सुबह 6 बजे नई बात आती है';

  @override
  String get homeAccounts => 'हिसाब-किताब';

  @override
  String get homeCropDoctor => 'फ़सल डॉक्टर';

  @override
  String homeMandiBig(String crop, String price) {
    return '$crop $price';
  }

  @override
  String homeMandiSmall(String mandi, String date) {
    return '$mandi सबसे ऊपर · $date';
  }

  @override
  String homeProfitBig(String amount) {
    return 'मुनाफ़ा $amount';
  }

  @override
  String homeDuesSmall(String amount) {
    return 'देना बाक़ी $amount';
  }

  @override
  String get homeCropBig => 'फ़ोटो से जाँच';

  @override
  String get homeCropSmall => 'बीमार पत्ते की फ़ोटो खींचिए';

  @override
  String get homeTalkLabel => 'बोलिए';

  @override
  String homeTalkExample(String crop, String worker) {
    return 'जैसे: “आज $crop का भाव?” · “$worker को 500 दिए”';
  }

  @override
  String get homeTalkExampleGeneric =>
      'जैसे: “आज का भाव?” · “500 का डीज़ल डलवाया”';

  @override
  String get briefingAudioFailed => 'आवाज़ नहीं चल पाई। नीचे पढ़ लें।';

  @override
  String homeDuesBoth(String pay, String receive) {
    return 'देना $pay · लेना $receive';
  }

  @override
  String get hisabTitle => 'हिसाब-किताब';

  @override
  String get hisabBack => 'वापस';

  @override
  String hisabSeason(String season, String year) {
    String _temp0 = intl.Intl.selectLogic(season, {
      'kharif': 'ख़रीफ़',
      'rabi': 'रबी',
      'zaid': 'ज़ायद',
      'other': 'सीज़न',
    });
    return '$_temp0 $year';
  }

  @override
  String get hisabWhoToPay => 'किसको देना है';

  @override
  String hisabPartyKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'labourer': 'मज़दूर',
      'dealer': 'दुकानदार',
      'trader': 'व्यापारी',
      'landowner': 'ज़मींदार',
      'other': 'दूसरा',
    });
    return '$_temp0';
  }

  @override
  String get hisabSpeakCta => 'बोलकर हिसाब लिखिए';

  @override
  String get hisabCostBarSemantics => 'ख़र्च का बँटवारा';

  @override
  String get cropStartTitle => 'बीमार पत्ते की फ़ोटो लीजिए';

  @override
  String get cropStartHint =>
      'पत्ते को पास से, अच्छी रोशनी में खींचिए। सारथी बीमारी पहचानेगा और उपाय बताएगा।';

  @override
  String get cropHowTitle => 'कैसे काम करता है';

  @override
  String get cropHow1 => 'फ़ोटो लीजिए';

  @override
  String get cropHow2 => 'सारथी 2–3 सवाल पूछेगा: फ़सल की उम्र, पिछला छिड़काव';

  @override
  String get cropHow3 => 'बीमारी, उपाय और ज़रूरत हो तो विशेषज्ञ का नंबर';

  @override
  String get cropKccLine => 'किसान कॉल सेंटर · 1800-180-1551';

  @override
  String get cropYourPhoto => 'आपकी फ़ोटो';

  @override
  String get cropMostLikely => 'सबसे संभावित';

  @override
  String cropConfChip(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'high': 'भरोसा: ज़्यादा',
      'medium': 'भरोसा: मध्यम',
      'other': 'भरोसा: कम',
    });
    return '$_temp0';
  }

  @override
  String get cropWhy => 'क्यों लगता है';

  @override
  String cropSymptom(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'yellow_leaves': 'पत्ते पीले पड़ रहे हैं',
      'lower_leaves_first': 'नीचे के पत्ते पहले पीले हुए',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String cropSymptomCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count और लक्षण मेल खाए',
      one: '1 और लक्षण मेल खाया',
    );
    return '$_temp0';
  }

  @override
  String cropSecond(String name, String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'high': 'ज़्यादा भरोसा',
      'medium': 'मध्यम भरोसा',
      'other': 'कम भरोसा',
    });
    return 'दूसरी संभावना: $name · $_temp0';
  }

  @override
  String get cropFirstTag => 'पहले';

  @override
  String get cropMedicineTag => 'दवा';

  @override
  String get cropRegNote => 'सिर्फ़ सरकार में पंजीकृत दवाएँ';

  @override
  String cropExpertLine(String phone) {
    return 'विशेषज्ञ से पूछें · $phone';
  }

  @override
  String get mandiBack => 'वापस';

  @override
  String get mandiCropsLabel => 'फ़सल';

  @override
  String get mandiPeriodLabel => 'अवधि';

  @override
  String mandiBestLabel(String mandi) {
    return 'आज सबसे अच्छा · $mandi';
  }

  @override
  String get mandiPerQuintal => 'प्रति क्विंटल';

  @override
  String mandiHeroNote(String date) {
    return '$date का भाव · सिर्फ़ जानकारी, बेचने की सलाह नहीं';
  }

  @override
  String mandiChartTitle(String mandi) {
    return '$mandi · पिछले दिन';
  }

  @override
  String mandiHighest(String price) {
    return 'सबसे ऊँचा $price';
  }

  @override
  String mandiLowest(String price) {
    return 'सबसे कम $price';
  }

  @override
  String get mandiYours => 'आपकी मंडियाँ आज';

  @override
  String mandiRankRow(String n, String mandi) {
    return '$n. $mandi';
  }

  @override
  String get mandiAsk => 'भाव के बारे में पूछिए';

  @override
  String get orbYouAreSpeaking => 'आप बोल रहे हैं';

  @override
  String get orbHint => 'भाव, हिसाब या फ़सल — कुछ भी पूछिए';

  @override
  String get orbEndTalk => 'बात ख़त्म करें';

  @override
  String get orbAskMore => 'और पूछिए';

  @override
  String orbExampleFor(String agent) {
    String _temp0 = intl.Intl.selectLogic(agent, {
      'mandi': 'जैसे: “देवास में गेहूँ का भाव?”',
      'hisaab': 'जैसे: “रामू को 500 दिए”',
      'crop': 'जैसे: “पत्तों पर धब्बे हैं, क्या करूँ?”',
      'other': 'जैसे: “आज का भाव?” · “500 का डीज़ल डलवाया”',
    });
    return '$_temp0';
  }

  @override
  String get orbSayItToo => 'बोलकर भी कह सकते हैं';

  @override
  String get orbConfirmExamples => '“हाँ” · “नहीं” · “नहीं, 400 लिखो”';

  @override
  String orbAgentChip(String agent) {
    String _temp0 = intl.Intl.selectLogic(agent, {
      'mandi': 'मंडी भाव',
      'hisaab': 'हिसाब-किताब',
      'crop': 'फ़सल डॉक्टर',
      'other': 'सारथी',
    });
    return '$_temp0';
  }

  @override
  String get cardConfirmTitle => 'पक्का करें';

  @override
  String get cardNotSavedYet => 'अभी सेव नहीं हुआ';

  @override
  String get cardWho => 'किसको';

  @override
  String get cardWhat => 'क्या';

  @override
  String get cardWhen => 'कब';

  @override
  String get cardToday => 'आज';

  @override
  String get cardYesterday => 'कल';

  @override
  String get cardConfirmYes => 'हाँ, सही है';

  @override
  String get cardNo => 'नहीं';

  @override
  String cardPriceTitle(String crop) {
    return '$crop · आज का भाव';
  }

  @override
  String cardPriceSubtitle(String date) {
    return '$date · ₹/क्विंटल';
  }

  @override
  String get cardTopMandi => 'सबसे ऊपर';

  @override
  String get cardSpeakAgain => 'फिर सुनाओ';

  @override
  String get cardFullPrices => 'पूरा भाव देखें';

  @override
  String orbAgentSpeaking(String agent) {
    return '$agent · बोल रहा है';
  }

  @override
  String orbAgentAsking(String agent) {
    return '$agent · पूछ रहा है';
  }

  @override
  String get orbPause => 'रोकें';

  @override
  String get orbResume => 'बोलें';

  @override
  String get orbPaused => 'रुका हुआ है';

  @override
  String get orbPhotoShort => 'फ़ोटो';

  @override
  String get orbOffline => 'नेटवर्क नहीं है';

  @override
  String get mandiTapHint => 'ग्राफ़ देखने के लिए मंडी चुनें';

  @override
  String get mandiOnChart => 'ग्राफ़ में';

  @override
  String get orbSpeakPlaceholder => 'बोलिए…';

  @override
  String get photoSending => 'फ़ोटो भेज रहे हैं…';
}

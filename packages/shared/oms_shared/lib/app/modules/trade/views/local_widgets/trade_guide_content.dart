import 'package:material_ui/material_ui.dart';

/// One topic of the Trade page user manual. The order is the order of the
/// steps in the full guide.
enum TradeGuideTopic {
  pickShare,
  readPrice,
  account,
  depth,
  side,
  orderType,
  price,
  quantity,
  advanced,
  review,
}

/// One step of the guide, in English and Bangla.
class TradeGuideStep {
  const TradeGuideStep({
    required this.topic,
    required this.icon,
    required this.titleEn,
    required this.titleBn,
    required this.pointsEn,
    required this.pointsBn,
    this.tipEn,
    this.tipBn,
  });

  final TradeGuideTopic topic;
  final IconData icon;
  final String titleEn;
  final String titleBn;
  final List<String> pointsEn;
  final List<String> pointsBn;
  final String? tipEn;
  final String? tipBn;

  String title(bool bangla) => bangla ? titleBn : titleEn;
  List<String> points(bool bangla) => bangla ? pointsBn : pointsEn;
  String? tip(bool bangla) => bangla ? tipBn : tipEn;
}

/// Text of the Trade page user manual (full guide and the info icons).
/// Help text only: it describes the page as it works, it changes nothing.
abstract final class TradeGuideContent {
  /// Guide language, shared by the full guide and the info tips while the
  /// app runs (English first, like the rest of the app).
  static final bangla = ValueNotifier<bool>(false);

  static TradeGuideStep of(TradeGuideTopic topic) =>
      steps.firstWhere((s) => s.topic == topic);

  static int indexOf(TradeGuideTopic topic) =>
      steps.indexWhere((s) => s.topic == topic);

  /// [n] in Bangla digits when [bangla] (৩ for 3), else as is.
  static String number(int n, bool bangla) {
    if (!bangla) return '$n';
    const digits = '০১২৩৪৫৬৭৮৯';
    return '$n'.split('').map((d) => digits[int.parse(d)]).join();
  }

  static const steps = <TradeGuideStep>[
    TradeGuideStep(
      topic: TradeGuideTopic.pickShare,
      icon: Icons.search_rounded,
      titleEn: 'Choose a share',
      titleBn: 'শেয়ার বেছে নিন',
      pointsEn: [
        'Tap the company name in the price card. Search by name or code, then tap a share: it opens here on the Trade page.',
        'You can also use the search icon at the top right; it opens the Details page of that share.',
        'The share you picked shows at the top of the page.',
      ],
      pointsBn: [
        'প্রাইস কার্ডে কোম্পানির নামে ট্যাপ করুন। নাম বা কোড লিখে সার্চ করুন, তারপর শেয়ারে ট্যাপ করুন: এটি এই Trade পেজেই খুলবে।',
        'উপরের ডান দিকের সার্চ আইকন দিয়েও শেয়ার খুঁজতে পারবেন; সেটি ওই শেয়ারের Details পেজ খোলে।',
        'বেছে নেওয়া শেয়ারের নাম পেজের উপরে দেখা যাবে।',
      ],
    ),
    TradeGuideStep(
      topic: TradeGuideTopic.readPrice,
      icon: Icons.show_chart_rounded,
      titleEn: 'Read the live price',
      titleBn: 'লাইভ দাম দেখুন',
      pointsEn: [
        'The big number is the last traded price (LTP). Green means up and red means down from yesterday; the % change is beside it.',
        "Open, High and Low are today's prices; Prev is yesterday's closing price.",
        "Max and Min are today's price limits (circuit breaker). Your price must be between Min and Max.",
        'Vol = shares traded, Val = value traded, Trd = number of trades.',
      ],
      pointsBn: [
        'বড় সংখ্যাটি সর্বশেষ লেনদেনের দাম (LTP)। সবুজ মানে গতকালের চেয়ে বেড়েছে, লাল মানে কমেছে; পাশে % পরিবর্তন দেখানো হয়।',
        'Open, High ও Low আজকের দাম; Prev হলো গতকালের ক্লোজিং দাম।',
        'Max ও Min আজকের দামের সীমা (সার্কিট ব্রেকার)। আপনার দাম অবশ্যই Min ও Max-এর মধ্যে হতে হবে।',
        'Vol = কতগুলো শেয়ার লেনদেন হয়েছে, Val = লেনদেনের মোট মূল্য, Trd = লেনদেনের সংখ্যা।',
      ],
      tipEn: 'Prices update live; you don\'t need to refresh.',
      tipBn: 'দাম লাইভ আপডেট হয়; রিফ্রেশ করার দরকার নেই।',
    ),
    TradeGuideStep(
      topic: TradeGuideTopic.account,
      icon: Icons.account_balance_wallet_outlined,
      titleEn: 'Check your account',
      titleBn: 'আপনার অ্যাকাউন্ট দেখুন',
      pointsEn: [
        'ID is your client code.',
        'Bal is your balance available for buying.',
        'Pos is how many shares of this company you can sell now.',
      ],
      pointsBn: [
        'ID হলো আপনার ক্লায়েন্ট কোড।',
        'Bal হলো শেয়ার কেনার জন্য আপনার ব্যালেন্স।',
        'Pos হলো এই কোম্পানির কতগুলো শেয়ার আপনি এখন বিক্রি করতে পারবেন।',
      ],
    ),
    TradeGuideStep(
      topic: TradeGuideTopic.depth,
      icon: Icons.stacked_bar_chart_rounded,
      titleEn: 'Use the market depth',
      titleBn: 'মার্কেট ডেপথ ব্যবহার করুন',
      pointsEn: [
        'Bid (left side) shows buyers: the price they offer and how many shares they want to buy.',
        'Ask (right side) shows sellers: the price they ask and how many shares they want to sell.',
        'Tap any row to put that price in the Price box.',
        'If there are more prices, tap Show More to see them.',
      ],
      pointsBn: [
        'Bid (বাম দিকে) ক্রেতাদের দেখায়: তারা কত দাম দিতে চায় এবং কতগুলো শেয়ার কিনতে চায়।',
        'Ask (ডান দিকে) বিক্রেতাদের দেখায়: তারা কত দাম চায় এবং কতগুলো শেয়ার বিক্রি করতে চায়।',
        'যেকোনো সারিতে ট্যাপ করলে সেই দাম Price বক্সে বসে যাবে।',
        'আরও দাম থাকলে সেগুলো দেখতে Show More-এ ট্যাপ করুন।',
      ],
      tipEn:
          'Buying at an Ask price, or selling at a Bid price, usually '
          'trades faster.',
      tipBn:
          'Ask-এর দামে কিনলে বা Bid-এর দামে বিক্রি করলে সাধারণত দ্রুত লেনদেন '
          'হয়।',
    ),
    TradeGuideStep(
      topic: TradeGuideTopic.side,
      icon: Icons.swap_horiz_rounded,
      titleEn: 'Choose Buy or Sell',
      titleBn: 'Buy অথবা Sell বেছে নিন',
      pointsEn: [
        'Tap Buy (green) or Sell (red) at the top of the form.',
        'The button at the bottom changes to match, for example “Buy GP” or “Sell GP”.',
        'To sell, you need shares of this company (see Pos).',
      ],
      pointsBn: [
        'ফর্মের উপরে Buy (সবুজ) অথবা Sell (লাল)-এ ট্যাপ করুন।',
        'নিচের বাটনও সেই অনুযায়ী বদলাবে, যেমন “Buy GP” বা “Sell GP”।',
        'বিক্রি করতে এই কোম্পানির শেয়ার থাকতে হবে (Pos দেখুন)।',
      ],
    ),
    TradeGuideStep(
      topic: TradeGuideTopic.orderType,
      icon: Icons.rule_rounded,
      titleEn: 'Pick the order type',
      titleBn: 'অর্ডারের ধরন বেছে নিন',
      pointsEn: [
        'Limit: the order trades only at your price or a better one. Best for most orders.',
        'Market: the order trades at the best price available now.',
        'Market At Based: a market order for special cases. If you are not sure, use Limit.',
      ],
      pointsBn: [
        'Limit: অর্ডারটি শুধু আপনার দামে বা তার চেয়ে ভালো দামে লেনদেন হবে। বেশিরভাগ অর্ডারের জন্য এটিই ভালো।',
        'Market: অর্ডারটি এখনকার সবচেয়ে ভালো দামে লেনদেন হবে।',
        'Market At Based: বিশেষ ক্ষেত্রে ব্যবহৃত মার্কেট অর্ডার। নিশ্চিত না হলে Limit ব্যবহার করুন।',
      ],
    ),
    TradeGuideStep(
      topic: TradeGuideTopic.price,
      icon: Icons.sell_outlined,
      titleEn: 'Set the price',
      titleBn: 'দাম ঠিক করুন',
      pointsEn: [
        'Type the price in BDT, or tap − or + to lower or raise it by one step.',
        'Or tap a row in the market depth to use that price.',
        'Keep the price between Min and Max shown in the price card.',
        'Market or Market At Based: no price to type. Buy is sent at the best buy price (lowest sell in the market depth), Sell at the best sell price (highest buy).',
      ],
      pointsBn: [
        'টাকায় দাম লিখুন, অথবা − বা + ট্যাপ করে এক ধাপ করে কমান বা বাড়ান।',
        'অথবা মার্কেট ডেপথের কোনো সারিতে ট্যাপ করে সেই দাম নিন।',
        'দাম প্রাইস কার্ডে দেখানো Min ও Max-এর মধ্যে রাখুন।',
        'Market বা Market At Based-এ দাম লিখতে হবে না। কেনার অর্ডার মার্কেট ডেপথের সবচেয়ে কম বিক্রির দামে, বিক্রির অর্ডার সবচেয়ে বেশি কেনার দামে পাঠানো হবে।',
      ],
    ),
    TradeGuideStep(
      topic: TradeGuideTopic.quantity,
      icon: Icons.pin_outlined,
      titleEn: 'Set the quantity',
      titleBn: 'পরিমাণ ঠিক করুন',
      pointsEn: [
        'Type how many shares you want.',
        'The quick buttons add shares to the quantity: +2 adds 2, +100 adds 100 and +1K adds 1,000. Tap again to add more.',
        'Disclosed qty (optional): only this many shares are shown to the market at a time. It cannot be more than the quantity.',
      ],
      pointsBn: [
        'কতগুলো শেয়ার চান তা লিখুন।',
        'দ্রুত বাটনগুলো পরিমাণের সাথে শেয়ার যোগ করে: +2 চাপলে ২টি, +100 চাপলে ১০০টি এবং +1K চাপলে ১,০০০টি যোগ হবে। আবার চাপলে আরও যোগ হবে।',
        'Disclosed qty (ঐচ্ছিক): মার্কেটে একবারে শুধু এতগুলো শেয়ার দেখানো হবে। এটি মোট পরিমাণের বেশি হতে পারবে না।',
      ],
      tipEn: 'To start again, clear the Quantity box and type a new number.',
      tipBn: 'নতুন করে শুরু করতে Quantity বক্স মুছে নতুন সংখ্যা লিখুন।',
    ),
    TradeGuideStep(
      topic: TradeGuideTopic.advanced,
      icon: Icons.tune_rounded,
      titleEn: 'Advanced options',
      titleBn: 'অ্যাডভান্সড অপশন',
      pointsEn: [
        'Validity: Day = active until the market closes today. IOC = trades what it can at once; the rest is cancelled. FOK = trades all at once, or the whole order is cancelled. Session = active for this session only.',
        'Type: Placed = sent to the exchange now (normal). Park = saved but not sent yet. Unpark = sends a parked order. If you are not sure, keep Placed.',
        'Min qty (optional): the order trades only if at least this many shares can trade. It cannot be more than the quantity.',
      ],
      pointsBn: [
        'Validity: Day = আজ মার্কেট বন্ধ হওয়া পর্যন্ত চালু থাকবে। IOC = এখনই যতটুকু লেনদেন সম্ভব হবে, বাকিটা বাতিল হবে। FOK = পুরোটা এখনই লেনদেন হবে, নইলে পুরো অর্ডার বাতিল হবে। Session = শুধু এই সেশনে চালু থাকবে।',
        'Type: Placed = এখনই এক্সচেঞ্জে পাঠানো হবে (সাধারণ)। Park = সেভ করে রাখা হবে, এখন পাঠানো হবে না। Unpark = Park করা অর্ডার পাঠানো হবে। নিশ্চিত না হলে Placed রাখুন।',
        'Min qty (ঐচ্ছিক): অন্তত এতগুলো শেয়ার লেনদেন হতে পারলেই অর্ডারটি হবে। এটি মোট পরিমাণের বেশি হতে পারবে না।',
      ],
    ),
    TradeGuideStep(
      topic: TradeGuideTopic.review,
      icon: Icons.task_alt_rounded,
      titleEn: 'Review and place the order',
      titleBn: 'যাচাই করে অর্ডার দিন',
      pointsEn: [
        'Order value at the bottom = price × quantity (fees not included).',
        'Tap the Buy or Sell button at the bottom.',
        'Check every detail on the confirm screen, then confirm.',
        'Track your order in Portfolio → Order List; while it is open, you can change or cancel it there.',
      ],
      pointsBn: [
        'নিচের Order value = দাম × পরিমাণ (ফি ছাড়া)।',
        'নিচের Buy অথবা Sell বাটনে ট্যাপ করুন।',
        'কনফার্ম স্ক্রিনে সব তথ্য ভালো করে মিলিয়ে দেখে কনফার্ম করুন।',
        'Portfolio → Order List-এ আপনার অর্ডার দেখুন; অর্ডার খোলা থাকা অবস্থায় সেখান থেকে বদলাতে বা বাতিল করতে পারবেন।',
      ],
      tipEn: 'If something is missing, the app will tell you what to fill in.',
      tipBn: 'কিছু বাকি থাকলে অ্যাপ জানিয়ে দেবে কী পূরণ করতে হবে।',
    ),
  ];
}

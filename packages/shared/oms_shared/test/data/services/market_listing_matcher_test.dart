import 'package:flutter_test/flutter_test.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/services/market_listing_matcher.dart';

void main() {
  const source = MarketModel(
    shortName: 'SURV23',
    orderBook: 'CSE_101001462',
    isinCode: 'BD000SURV234',
    board: 'Main Board',
  );

  test('matches the stored listing by normalized ISIN code and board', () {
    const sameListing = MarketModel(
      shortName: 'SURV23',
      orderBook: 254555,
      isinCode: ' bd000-surv234 ',
      board: ' main-board ',
    );
    const wrongIsin = MarketModel(
      isinCode: 'BD000OTHER234',
      board: 'Main Board',
    );
    const wrongBoard = MarketModel(
      isinCode: 'BD000SURV234',
      board: 'SME Board',
    );

    expect(MarketListingMatcher.isSameListing(source, sameListing), isTrue);
    expect(MarketListingMatcher.isSameListing(source, wrongIsin), isFalse);
    expect(MarketListingMatcher.isSameListing(source, wrongBoard), isFalse);
    expect(
      MarketListingMatcher.findSameListing(source, [wrongIsin, sameListing]),
      sameListing,
    );
    expect(
      MarketListingMatcher.findSameListing(source, [wrongIsin, wrongBoard]),
      isNull,
    );
  });

  test('missing ISIN or board never counts as a match', () {
    expect(
      MarketListingMatcher.isSameListing(
        source,
        const MarketModel(isinCode: 'BD000SURV234'),
      ),
      isFalse,
    );
    expect(
      MarketListingMatcher.isSameListing(
        const MarketModel(board: 'Main Board'),
        source,
      ),
      isFalse,
    );
  });

  test('PUBLIC listing never matches BLOCK/BUYIN and prefers PUBLIC over BLOCK', () {
    const publicSource = MarketModel(
      shortName: 'GP',
      orderBook: 101,
      isinCode: 'BD0001GP0001',
      board: 'Main Board',
      group: 'PUBLIC',
    );
    const cseBlock = MarketModel(
      shortName: 'GP',
      orderBook: 'CSE_901',
      isinCode: 'BD0001GP0001',
      board: 'Main Board',
      group: 'BLOCK',
      last: 0,
    );
    const cseBuyin = MarketModel(
      shortName: 'GP',
      orderBook: 'CSE_902',
      isinCode: 'BD0001GP0001',
      board: 'Main Board',
      group: 'BUYIN',
      last: 0,
    );
    const csePublic = MarketModel(
      shortName: 'GP',
      orderBook: 'CSE_7',
      isinCode: 'BD0001GP0001',
      board: 'Main Board',
      group: 'PUBLIC',
      last: 255.4,
    );
    const cseSpot = MarketModel(
      shortName: 'GP',
      orderBook: 'CSE_8',
      isinCode: 'BD0001GP0001',
      board: 'Main Board',
      group: 'SPUBLIC',
      last: 254.0,
    );

    expect(MarketListingMatcher.isSameListing(publicSource, cseBlock), isFalse);
    expect(MarketListingMatcher.isSameListing(publicSource, cseBuyin), isFalse);
    expect(MarketListingMatcher.isSameListing(publicSource, csePublic), isTrue);
    expect(MarketListingMatcher.isSameListing(publicSource, cseSpot), isTrue);

    // Even if BLOCK & SPUBLIC appear first in the feed, PUBLIC wins.
    expect(
      MarketListingMatcher.findSameListing(publicSource, [
        cseBlock,
        cseBuyin,
        cseSpot,
        csePublic,
      ]),
      csePublic,
    );

    // When source.group is absent, PUBLIC still beats BLOCK.
    const noGroupSource = MarketModel(
      shortName: 'GP',
      orderBook: 101,
      isinCode: 'BD0001GP0001',
      board: 'Main Board',
    );
    expect(
      MarketListingMatcher.findSameListing(noGroupSource, [
        cseBlock,
        csePublic,
      ]),
      csePublic,
    );
  });
}

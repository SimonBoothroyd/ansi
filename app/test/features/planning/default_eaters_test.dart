/// Who a new meal lists before anyone picks (0062): the members who eat here
/// by default, or everyone when nobody does.
library;

import 'package:ansi/features/planning/domain/planning.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const simon = Member(id: 's', displayName: 'Simon');
  const wren = Member(id: 'w', displayName: 'Wren');
  const wrenAway = Member(id: 'w', displayName: 'Wren', eatsByDefault: false);

  test('everyone, while everyone eats here', () {
    expect(defaultEaterIds([simon, wren]), {'s', 'w'});
  });

  test('not someone who usually eats elsewhere', () {
    expect(defaultEaterIds([simon, wrenAway]), {'s'});
  });

  test('everyone when nobody is marked, because a meal needs an eater', () {
    expect(defaultEaterIds([wrenAway]), {'w'});
    expect(defaultEaterIds(const []), isEmpty);
  });
}

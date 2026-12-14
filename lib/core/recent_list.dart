/// Most-recently-used list: newest first, no duplicates, bounded length.
class RecentList<T> {
  RecentList({this.max = 4}) : assert(max > 0);
  final int max;
  final List<T> _items = [];

  List<T> get items => List.unmodifiable(_items);

  void use(T item) {
    _items.remove(item);
    _items.insert(0, item);
    if (_items.length > max) _items.removeRange(max, _items.length);
  }
}

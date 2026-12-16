// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'planning.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$Member {

 String get id; String get displayName;/// The person's usual portion as a multiple of one recipe serving, in
/// quarter steps from 0.25 to 3. Read through [demandPortions].
 double get portionFactor;/// Whether the person is in this household now: the household their
/// phone was last moved to (0062). A new meal lists the people who are
/// here, so someone away is left off until they visit. Any meal can still
/// add them. Set by the server, never by hand.
 bool get isHere;
/// Create a copy of Member
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$MemberCopyWith<Member> get copyWith => _$MemberCopyWithImpl<Member>(this as Member, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Member&&(identical(other.id, id) || other.id == id)&&(identical(other.displayName, displayName) || other.displayName == displayName)&&(identical(other.portionFactor, portionFactor) || other.portionFactor == portionFactor)&&(identical(other.isHere, isHere) || other.isHere == isHere));
}


@override
int get hashCode => Object.hash(runtimeType,id,displayName,portionFactor,isHere);

@override
String toString() {
  return 'Member(id: $id, displayName: $displayName, portionFactor: $portionFactor, isHere: $isHere)';
}


}

/// @nodoc
abstract mixin class $MemberCopyWith<$Res>  {
  factory $MemberCopyWith(Member value, $Res Function(Member) _then) = _$MemberCopyWithImpl;
@useResult
$Res call({
 String id, String displayName, double portionFactor, bool isHere
});




}
/// @nodoc
class _$MemberCopyWithImpl<$Res>
    implements $MemberCopyWith<$Res> {
  _$MemberCopyWithImpl(this._self, this._then);

  final Member _self;
  final $Res Function(Member) _then;

/// Create a copy of Member
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? displayName = null,Object? portionFactor = null,Object? isHere = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,displayName: null == displayName ? _self.displayName : displayName // ignore: cast_nullable_to_non_nullable
as String,portionFactor: null == portionFactor ? _self.portionFactor : portionFactor // ignore: cast_nullable_to_non_nullable
as double,isHere: null == isHere ? _self.isHere : isHere // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [Member].
extension MemberPatterns on Member {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Member value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Member() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Member value)  $default,){
final _that = this;
switch (_that) {
case _Member():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Member value)?  $default,){
final _that = this;
switch (_that) {
case _Member() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String displayName,  double portionFactor,  bool isHere)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Member() when $default != null:
return $default(_that.id,_that.displayName,_that.portionFactor,_that.isHere);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String displayName,  double portionFactor,  bool isHere)  $default,) {final _that = this;
switch (_that) {
case _Member():
return $default(_that.id,_that.displayName,_that.portionFactor,_that.isHere);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String displayName,  double portionFactor,  bool isHere)?  $default,) {final _that = this;
switch (_that) {
case _Member() when $default != null:
return $default(_that.id,_that.displayName,_that.portionFactor,_that.isHere);case _:
  return null;

}
}

}

/// @nodoc


class _Member extends Member {
  const _Member({required this.id, required this.displayName, this.portionFactor = 1.0, this.isHere = true}): super._();
  

@override final  String id;
@override final  String displayName;
/// The person's usual portion as a multiple of one recipe serving, in
/// quarter steps from 0.25 to 3. Read through [demandPortions].
@override@JsonKey() final  double portionFactor;
/// Whether the person is in this household now: the household their
/// phone was last moved to (0062). A new meal lists the people who are
/// here, so someone away is left off until they visit. Any meal can still
/// add them. Set by the server, never by hand.
@override@JsonKey() final  bool isHere;

/// Create a copy of Member
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$MemberCopyWith<_Member> get copyWith => __$MemberCopyWithImpl<_Member>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _Member&&(identical(other.id, id) || other.id == id)&&(identical(other.displayName, displayName) || other.displayName == displayName)&&(identical(other.portionFactor, portionFactor) || other.portionFactor == portionFactor)&&(identical(other.isHere, isHere) || other.isHere == isHere));
}


@override
int get hashCode => Object.hash(runtimeType,id,displayName,portionFactor,isHere);

@override
String toString() {
  return 'Member(id: $id, displayName: $displayName, portionFactor: $portionFactor, isHere: $isHere)';
}


}

/// @nodoc
abstract mixin class _$MemberCopyWith<$Res> implements $MemberCopyWith<$Res> {
  factory _$MemberCopyWith(_Member value, $Res Function(_Member) _then) = __$MemberCopyWithImpl;
@override @useResult
$Res call({
 String id, String displayName, double portionFactor, bool isHere
});




}
/// @nodoc
class __$MemberCopyWithImpl<$Res>
    implements _$MemberCopyWith<$Res> {
  __$MemberCopyWithImpl(this._self, this._then);

  final _Member _self;
  final $Res Function(_Member) _then;

/// Create a copy of Member
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? displayName = null,Object? portionFactor = null,Object? isHere = null,}) {
  return _then(_Member(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,displayName: null == displayName ? _self.displayName : displayName // ignore: cast_nullable_to_non_nullable
as String,portionFactor: null == portionFactor ? _self.portionFactor : portionFactor // ignore: cast_nullable_to_non_nullable
as double,isHere: null == isHere ? _self.isHere : isHere // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc
mixin _$PlanEntry {

 String get id; int get dayOfWeek; String get mealSlot;/// The dish, when this meal is a recipe.
 String? get recipeId; String? get recipeTitle;/// The vocabulary row, when this meal is a bare ingredient.
 String? get ingredientId; String? get ingredientName;/// The words of a meal eaten out, e.g. "Office lunch".
 String? get label;/// One portion's stated macros for a meal eaten out. Null means not stated,
/// never zero. Always null on the other two kinds.
 Macros? get macros;/// The amount of one portion of an ingredient meal. Null (with [unit])
/// states no amount and contributes nothing to a total. Always null on the
/// other two kinds.
 double? get quantity; Unit? get unit;/// The persisted `measure_id`, kept even while [measure] is unresolved so a
/// re-save never wipes the FK.
 String? get measureId;/// The resolved named measure ("1 bar"); [unit] then holds the count
/// fallback (`piece`).
 Measure? get measure;/// The vocab row's macros, basis and density, denormalised so the week's
/// macro sum needs no second watch. Null on a recipe meal and on an
/// ingredient meal whose row has not synced.
 IngredientNutrition? get nutrition; List<String> get eaterIds;/// How many portions to cook for; null tracks the eater count.
 int? get portions;/// Who said they ate this meal, and when: member id → the time they gave.
/// Ticking never edits the plan, so [eaterIds] and [portions] stay what
/// was cooked for. Only an eater's tick counts ([eatenBy]).
 Map<String, DateTime> get eatenAt;/// Set on a substitute: the planned meal this was eaten instead of. A
/// substitute is never one of a week's planned meals; it hangs off the
/// meal it replaced, in [had].
 String? get insteadOf;/// What each member had instead of this meal: member id → the
/// substitute. Never cooked, bought or costed; counted only in what that
/// member ate.
 Map<String, PlanEntry> get had;/// The cooking (one pot) this recipe meal is cooked in or eaten from:
/// set at its group's first tick, or when it is planned from a pot. Null
/// before; such meals group by shelf life within their week. A cooking is
/// bought and costed in the week of its earliest meal only.
 String? get cooking;/// The first day (`YYYY-MM-DD`) of the week whose cooking this meal eats
/// from, where that is another week than its own: that week's variant is
/// what the pot holds. Derived on read, never stored.
 String? get cookedInWeek;/// Whether this meal eats from food bought in no week (said by hand, or
/// its cooking taken away): no week's variant is known, so the recipe
/// stands as written. Derived on read, never stored.
 bool get boughtNowhere;/// The feast this dish is one of. Week shows a feast's dishes as the
/// feast's one row, never as meals of their own.
 String? get feastId;/// When the row was written. A substitute without a time of its own in
/// [eatenAt] was eaten when it was said ([hadAt]).
 DateTime? get createdAt;
/// Create a copy of PlanEntry
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PlanEntryCopyWith<PlanEntry> get copyWith => _$PlanEntryCopyWithImpl<PlanEntry>(this as PlanEntry, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PlanEntry&&(identical(other.id, id) || other.id == id)&&(identical(other.dayOfWeek, dayOfWeek) || other.dayOfWeek == dayOfWeek)&&(identical(other.mealSlot, mealSlot) || other.mealSlot == mealSlot)&&(identical(other.recipeId, recipeId) || other.recipeId == recipeId)&&(identical(other.recipeTitle, recipeTitle) || other.recipeTitle == recipeTitle)&&(identical(other.ingredientId, ingredientId) || other.ingredientId == ingredientId)&&(identical(other.ingredientName, ingredientName) || other.ingredientName == ingredientName)&&(identical(other.label, label) || other.label == label)&&(identical(other.macros, macros) || other.macros == macros)&&(identical(other.quantity, quantity) || other.quantity == quantity)&&(identical(other.unit, unit) || other.unit == unit)&&(identical(other.measureId, measureId) || other.measureId == measureId)&&(identical(other.measure, measure) || other.measure == measure)&&(identical(other.nutrition, nutrition) || other.nutrition == nutrition)&&const DeepCollectionEquality().equals(other.eaterIds, eaterIds)&&(identical(other.portions, portions) || other.portions == portions)&&const DeepCollectionEquality().equals(other.eatenAt, eatenAt)&&(identical(other.insteadOf, insteadOf) || other.insteadOf == insteadOf)&&const DeepCollectionEquality().equals(other.had, had)&&(identical(other.cooking, cooking) || other.cooking == cooking)&&(identical(other.cookedInWeek, cookedInWeek) || other.cookedInWeek == cookedInWeek)&&(identical(other.boughtNowhere, boughtNowhere) || other.boughtNowhere == boughtNowhere)&&(identical(other.feastId, feastId) || other.feastId == feastId)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt));
}


@override
int get hashCode => Object.hashAll([runtimeType,id,dayOfWeek,mealSlot,recipeId,recipeTitle,ingredientId,ingredientName,label,macros,quantity,unit,measureId,measure,nutrition,const DeepCollectionEquality().hash(eaterIds),portions,const DeepCollectionEquality().hash(eatenAt),insteadOf,const DeepCollectionEquality().hash(had),cooking,cookedInWeek,boughtNowhere,feastId,createdAt]);

@override
String toString() {
  return 'PlanEntry(id: $id, dayOfWeek: $dayOfWeek, mealSlot: $mealSlot, recipeId: $recipeId, recipeTitle: $recipeTitle, ingredientId: $ingredientId, ingredientName: $ingredientName, label: $label, macros: $macros, quantity: $quantity, unit: $unit, measureId: $measureId, measure: $measure, nutrition: $nutrition, eaterIds: $eaterIds, portions: $portions, eatenAt: $eatenAt, insteadOf: $insteadOf, had: $had, cooking: $cooking, cookedInWeek: $cookedInWeek, boughtNowhere: $boughtNowhere, feastId: $feastId, createdAt: $createdAt)';
}


}

/// @nodoc
abstract mixin class $PlanEntryCopyWith<$Res>  {
  factory $PlanEntryCopyWith(PlanEntry value, $Res Function(PlanEntry) _then) = _$PlanEntryCopyWithImpl;
@useResult
$Res call({
 String id, int dayOfWeek, String mealSlot, String? recipeId, String? recipeTitle, String? ingredientId, String? ingredientName, String? label, Macros? macros, double? quantity, Unit? unit, String? measureId, Measure? measure, IngredientNutrition? nutrition, List<String> eaterIds, int? portions, Map<String, DateTime> eatenAt, String? insteadOf, Map<String, PlanEntry> had, String? cooking, String? cookedInWeek, bool boughtNowhere, String? feastId, DateTime? createdAt
});




}
/// @nodoc
class _$PlanEntryCopyWithImpl<$Res>
    implements $PlanEntryCopyWith<$Res> {
  _$PlanEntryCopyWithImpl(this._self, this._then);

  final PlanEntry _self;
  final $Res Function(PlanEntry) _then;

/// Create a copy of PlanEntry
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? dayOfWeek = null,Object? mealSlot = null,Object? recipeId = freezed,Object? recipeTitle = freezed,Object? ingredientId = freezed,Object? ingredientName = freezed,Object? label = freezed,Object? macros = freezed,Object? quantity = freezed,Object? unit = freezed,Object? measureId = freezed,Object? measure = freezed,Object? nutrition = freezed,Object? eaterIds = null,Object? portions = freezed,Object? eatenAt = null,Object? insteadOf = freezed,Object? had = null,Object? cooking = freezed,Object? cookedInWeek = freezed,Object? boughtNowhere = null,Object? feastId = freezed,Object? createdAt = freezed,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,dayOfWeek: null == dayOfWeek ? _self.dayOfWeek : dayOfWeek // ignore: cast_nullable_to_non_nullable
as int,mealSlot: null == mealSlot ? _self.mealSlot : mealSlot // ignore: cast_nullable_to_non_nullable
as String,recipeId: freezed == recipeId ? _self.recipeId : recipeId // ignore: cast_nullable_to_non_nullable
as String?,recipeTitle: freezed == recipeTitle ? _self.recipeTitle : recipeTitle // ignore: cast_nullable_to_non_nullable
as String?,ingredientId: freezed == ingredientId ? _self.ingredientId : ingredientId // ignore: cast_nullable_to_non_nullable
as String?,ingredientName: freezed == ingredientName ? _self.ingredientName : ingredientName // ignore: cast_nullable_to_non_nullable
as String?,label: freezed == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String?,macros: freezed == macros ? _self.macros : macros // ignore: cast_nullable_to_non_nullable
as Macros?,quantity: freezed == quantity ? _self.quantity : quantity // ignore: cast_nullable_to_non_nullable
as double?,unit: freezed == unit ? _self.unit : unit // ignore: cast_nullable_to_non_nullable
as Unit?,measureId: freezed == measureId ? _self.measureId : measureId // ignore: cast_nullable_to_non_nullable
as String?,measure: freezed == measure ? _self.measure : measure // ignore: cast_nullable_to_non_nullable
as Measure?,nutrition: freezed == nutrition ? _self.nutrition : nutrition // ignore: cast_nullable_to_non_nullable
as IngredientNutrition?,eaterIds: null == eaterIds ? _self.eaterIds : eaterIds // ignore: cast_nullable_to_non_nullable
as List<String>,portions: freezed == portions ? _self.portions : portions // ignore: cast_nullable_to_non_nullable
as int?,eatenAt: null == eatenAt ? _self.eatenAt : eatenAt // ignore: cast_nullable_to_non_nullable
as Map<String, DateTime>,insteadOf: freezed == insteadOf ? _self.insteadOf : insteadOf // ignore: cast_nullable_to_non_nullable
as String?,had: null == had ? _self.had : had // ignore: cast_nullable_to_non_nullable
as Map<String, PlanEntry>,cooking: freezed == cooking ? _self.cooking : cooking // ignore: cast_nullable_to_non_nullable
as String?,cookedInWeek: freezed == cookedInWeek ? _self.cookedInWeek : cookedInWeek // ignore: cast_nullable_to_non_nullable
as String?,boughtNowhere: null == boughtNowhere ? _self.boughtNowhere : boughtNowhere // ignore: cast_nullable_to_non_nullable
as bool,feastId: freezed == feastId ? _self.feastId : feastId // ignore: cast_nullable_to_non_nullable
as String?,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

}


/// Adds pattern-matching-related methods to [PlanEntry].
extension PlanEntryPatterns on PlanEntry {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PlanEntry value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PlanEntry() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PlanEntry value)  $default,){
final _that = this;
switch (_that) {
case _PlanEntry():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PlanEntry value)?  $default,){
final _that = this;
switch (_that) {
case _PlanEntry() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  int dayOfWeek,  String mealSlot,  String? recipeId,  String? recipeTitle,  String? ingredientId,  String? ingredientName,  String? label,  Macros? macros,  double? quantity,  Unit? unit,  String? measureId,  Measure? measure,  IngredientNutrition? nutrition,  List<String> eaterIds,  int? portions,  Map<String, DateTime> eatenAt,  String? insteadOf,  Map<String, PlanEntry> had,  String? cooking,  String? cookedInWeek,  bool boughtNowhere,  String? feastId,  DateTime? createdAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PlanEntry() when $default != null:
return $default(_that.id,_that.dayOfWeek,_that.mealSlot,_that.recipeId,_that.recipeTitle,_that.ingredientId,_that.ingredientName,_that.label,_that.macros,_that.quantity,_that.unit,_that.measureId,_that.measure,_that.nutrition,_that.eaterIds,_that.portions,_that.eatenAt,_that.insteadOf,_that.had,_that.cooking,_that.cookedInWeek,_that.boughtNowhere,_that.feastId,_that.createdAt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  int dayOfWeek,  String mealSlot,  String? recipeId,  String? recipeTitle,  String? ingredientId,  String? ingredientName,  String? label,  Macros? macros,  double? quantity,  Unit? unit,  String? measureId,  Measure? measure,  IngredientNutrition? nutrition,  List<String> eaterIds,  int? portions,  Map<String, DateTime> eatenAt,  String? insteadOf,  Map<String, PlanEntry> had,  String? cooking,  String? cookedInWeek,  bool boughtNowhere,  String? feastId,  DateTime? createdAt)  $default,) {final _that = this;
switch (_that) {
case _PlanEntry():
return $default(_that.id,_that.dayOfWeek,_that.mealSlot,_that.recipeId,_that.recipeTitle,_that.ingredientId,_that.ingredientName,_that.label,_that.macros,_that.quantity,_that.unit,_that.measureId,_that.measure,_that.nutrition,_that.eaterIds,_that.portions,_that.eatenAt,_that.insteadOf,_that.had,_that.cooking,_that.cookedInWeek,_that.boughtNowhere,_that.feastId,_that.createdAt);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  int dayOfWeek,  String mealSlot,  String? recipeId,  String? recipeTitle,  String? ingredientId,  String? ingredientName,  String? label,  Macros? macros,  double? quantity,  Unit? unit,  String? measureId,  Measure? measure,  IngredientNutrition? nutrition,  List<String> eaterIds,  int? portions,  Map<String, DateTime> eatenAt,  String? insteadOf,  Map<String, PlanEntry> had,  String? cooking,  String? cookedInWeek,  bool boughtNowhere,  String? feastId,  DateTime? createdAt)?  $default,) {final _that = this;
switch (_that) {
case _PlanEntry() when $default != null:
return $default(_that.id,_that.dayOfWeek,_that.mealSlot,_that.recipeId,_that.recipeTitle,_that.ingredientId,_that.ingredientName,_that.label,_that.macros,_that.quantity,_that.unit,_that.measureId,_that.measure,_that.nutrition,_that.eaterIds,_that.portions,_that.eatenAt,_that.insteadOf,_that.had,_that.cooking,_that.cookedInWeek,_that.boughtNowhere,_that.feastId,_that.createdAt);case _:
  return null;

}
}

}

/// @nodoc


class _PlanEntry extends PlanEntry {
  const _PlanEntry({required this.id, required this.dayOfWeek, required this.mealSlot, this.recipeId, this.recipeTitle, this.ingredientId, this.ingredientName, this.label, this.macros, this.quantity, this.unit, this.measureId, this.measure, this.nutrition, final  List<String> eaterIds = const <String>[], this.portions, final  Map<String, DateTime> eatenAt = const <String, DateTime>{}, this.insteadOf, final  Map<String, PlanEntry> had = const <String, PlanEntry>{}, this.cooking, this.cookedInWeek, this.boughtNowhere = false, this.feastId, this.createdAt}): _eaterIds = eaterIds,_eatenAt = eatenAt,_had = had,super._();
  

@override final  String id;
@override final  int dayOfWeek;
@override final  String mealSlot;
/// The dish, when this meal is a recipe.
@override final  String? recipeId;
@override final  String? recipeTitle;
/// The vocabulary row, when this meal is a bare ingredient.
@override final  String? ingredientId;
@override final  String? ingredientName;
/// The words of a meal eaten out, e.g. "Office lunch".
@override final  String? label;
/// One portion's stated macros for a meal eaten out. Null means not stated,
/// never zero. Always null on the other two kinds.
@override final  Macros? macros;
/// The amount of one portion of an ingredient meal. Null (with [unit])
/// states no amount and contributes nothing to a total. Always null on the
/// other two kinds.
@override final  double? quantity;
@override final  Unit? unit;
/// The persisted `measure_id`, kept even while [measure] is unresolved so a
/// re-save never wipes the FK.
@override final  String? measureId;
/// The resolved named measure ("1 bar"); [unit] then holds the count
/// fallback (`piece`).
@override final  Measure? measure;
/// The vocab row's macros, basis and density, denormalised so the week's
/// macro sum needs no second watch. Null on a recipe meal and on an
/// ingredient meal whose row has not synced.
@override final  IngredientNutrition? nutrition;
 final  List<String> _eaterIds;
@override@JsonKey() List<String> get eaterIds {
  if (_eaterIds is EqualUnmodifiableListView) return _eaterIds;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_eaterIds);
}

/// How many portions to cook for; null tracks the eater count.
@override final  int? portions;
/// Who said they ate this meal, and when: member id → the time they gave.
/// Ticking never edits the plan, so [eaterIds] and [portions] stay what
/// was cooked for. Only an eater's tick counts ([eatenBy]).
 final  Map<String, DateTime> _eatenAt;
/// Who said they ate this meal, and when: member id → the time they gave.
/// Ticking never edits the plan, so [eaterIds] and [portions] stay what
/// was cooked for. Only an eater's tick counts ([eatenBy]).
@override@JsonKey() Map<String, DateTime> get eatenAt {
  if (_eatenAt is EqualUnmodifiableMapView) return _eatenAt;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_eatenAt);
}

/// Set on a substitute: the planned meal this was eaten instead of. A
/// substitute is never one of a week's planned meals; it hangs off the
/// meal it replaced, in [had].
@override final  String? insteadOf;
/// What each member had instead of this meal: member id → the
/// substitute. Never cooked, bought or costed; counted only in what that
/// member ate.
 final  Map<String, PlanEntry> _had;
/// What each member had instead of this meal: member id → the
/// substitute. Never cooked, bought or costed; counted only in what that
/// member ate.
@override@JsonKey() Map<String, PlanEntry> get had {
  if (_had is EqualUnmodifiableMapView) return _had;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_had);
}

/// The cooking (one pot) this recipe meal is cooked in or eaten from:
/// set at its group's first tick, or when it is planned from a pot. Null
/// before; such meals group by shelf life within their week. A cooking is
/// bought and costed in the week of its earliest meal only.
@override final  String? cooking;
/// The first day (`YYYY-MM-DD`) of the week whose cooking this meal eats
/// from, where that is another week than its own: that week's variant is
/// what the pot holds. Derived on read, never stored.
@override final  String? cookedInWeek;
/// Whether this meal eats from food bought in no week (said by hand, or
/// its cooking taken away): no week's variant is known, so the recipe
/// stands as written. Derived on read, never stored.
@override@JsonKey() final  bool boughtNowhere;
/// The feast this dish is one of. Week shows a feast's dishes as the
/// feast's one row, never as meals of their own.
@override final  String? feastId;
/// When the row was written. A substitute without a time of its own in
/// [eatenAt] was eaten when it was said ([hadAt]).
@override final  DateTime? createdAt;

/// Create a copy of PlanEntry
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PlanEntryCopyWith<_PlanEntry> get copyWith => __$PlanEntryCopyWithImpl<_PlanEntry>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _PlanEntry&&(identical(other.id, id) || other.id == id)&&(identical(other.dayOfWeek, dayOfWeek) || other.dayOfWeek == dayOfWeek)&&(identical(other.mealSlot, mealSlot) || other.mealSlot == mealSlot)&&(identical(other.recipeId, recipeId) || other.recipeId == recipeId)&&(identical(other.recipeTitle, recipeTitle) || other.recipeTitle == recipeTitle)&&(identical(other.ingredientId, ingredientId) || other.ingredientId == ingredientId)&&(identical(other.ingredientName, ingredientName) || other.ingredientName == ingredientName)&&(identical(other.label, label) || other.label == label)&&(identical(other.macros, macros) || other.macros == macros)&&(identical(other.quantity, quantity) || other.quantity == quantity)&&(identical(other.unit, unit) || other.unit == unit)&&(identical(other.measureId, measureId) || other.measureId == measureId)&&(identical(other.measure, measure) || other.measure == measure)&&(identical(other.nutrition, nutrition) || other.nutrition == nutrition)&&const DeepCollectionEquality().equals(other._eaterIds, _eaterIds)&&(identical(other.portions, portions) || other.portions == portions)&&const DeepCollectionEquality().equals(other._eatenAt, _eatenAt)&&(identical(other.insteadOf, insteadOf) || other.insteadOf == insteadOf)&&const DeepCollectionEquality().equals(other._had, _had)&&(identical(other.cooking, cooking) || other.cooking == cooking)&&(identical(other.cookedInWeek, cookedInWeek) || other.cookedInWeek == cookedInWeek)&&(identical(other.boughtNowhere, boughtNowhere) || other.boughtNowhere == boughtNowhere)&&(identical(other.feastId, feastId) || other.feastId == feastId)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt));
}


@override
int get hashCode => Object.hashAll([runtimeType,id,dayOfWeek,mealSlot,recipeId,recipeTitle,ingredientId,ingredientName,label,macros,quantity,unit,measureId,measure,nutrition,const DeepCollectionEquality().hash(_eaterIds),portions,const DeepCollectionEquality().hash(_eatenAt),insteadOf,const DeepCollectionEquality().hash(_had),cooking,cookedInWeek,boughtNowhere,feastId,createdAt]);

@override
String toString() {
  return 'PlanEntry(id: $id, dayOfWeek: $dayOfWeek, mealSlot: $mealSlot, recipeId: $recipeId, recipeTitle: $recipeTitle, ingredientId: $ingredientId, ingredientName: $ingredientName, label: $label, macros: $macros, quantity: $quantity, unit: $unit, measureId: $measureId, measure: $measure, nutrition: $nutrition, eaterIds: $eaterIds, portions: $portions, eatenAt: $eatenAt, insteadOf: $insteadOf, had: $had, cooking: $cooking, cookedInWeek: $cookedInWeek, boughtNowhere: $boughtNowhere, feastId: $feastId, createdAt: $createdAt)';
}


}

/// @nodoc
abstract mixin class _$PlanEntryCopyWith<$Res> implements $PlanEntryCopyWith<$Res> {
  factory _$PlanEntryCopyWith(_PlanEntry value, $Res Function(_PlanEntry) _then) = __$PlanEntryCopyWithImpl;
@override @useResult
$Res call({
 String id, int dayOfWeek, String mealSlot, String? recipeId, String? recipeTitle, String? ingredientId, String? ingredientName, String? label, Macros? macros, double? quantity, Unit? unit, String? measureId, Measure? measure, IngredientNutrition? nutrition, List<String> eaterIds, int? portions, Map<String, DateTime> eatenAt, String? insteadOf, Map<String, PlanEntry> had, String? cooking, String? cookedInWeek, bool boughtNowhere, String? feastId, DateTime? createdAt
});




}
/// @nodoc
class __$PlanEntryCopyWithImpl<$Res>
    implements _$PlanEntryCopyWith<$Res> {
  __$PlanEntryCopyWithImpl(this._self, this._then);

  final _PlanEntry _self;
  final $Res Function(_PlanEntry) _then;

/// Create a copy of PlanEntry
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? dayOfWeek = null,Object? mealSlot = null,Object? recipeId = freezed,Object? recipeTitle = freezed,Object? ingredientId = freezed,Object? ingredientName = freezed,Object? label = freezed,Object? macros = freezed,Object? quantity = freezed,Object? unit = freezed,Object? measureId = freezed,Object? measure = freezed,Object? nutrition = freezed,Object? eaterIds = null,Object? portions = freezed,Object? eatenAt = null,Object? insteadOf = freezed,Object? had = null,Object? cooking = freezed,Object? cookedInWeek = freezed,Object? boughtNowhere = null,Object? feastId = freezed,Object? createdAt = freezed,}) {
  return _then(_PlanEntry(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,dayOfWeek: null == dayOfWeek ? _self.dayOfWeek : dayOfWeek // ignore: cast_nullable_to_non_nullable
as int,mealSlot: null == mealSlot ? _self.mealSlot : mealSlot // ignore: cast_nullable_to_non_nullable
as String,recipeId: freezed == recipeId ? _self.recipeId : recipeId // ignore: cast_nullable_to_non_nullable
as String?,recipeTitle: freezed == recipeTitle ? _self.recipeTitle : recipeTitle // ignore: cast_nullable_to_non_nullable
as String?,ingredientId: freezed == ingredientId ? _self.ingredientId : ingredientId // ignore: cast_nullable_to_non_nullable
as String?,ingredientName: freezed == ingredientName ? _self.ingredientName : ingredientName // ignore: cast_nullable_to_non_nullable
as String?,label: freezed == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String?,macros: freezed == macros ? _self.macros : macros // ignore: cast_nullable_to_non_nullable
as Macros?,quantity: freezed == quantity ? _self.quantity : quantity // ignore: cast_nullable_to_non_nullable
as double?,unit: freezed == unit ? _self.unit : unit // ignore: cast_nullable_to_non_nullable
as Unit?,measureId: freezed == measureId ? _self.measureId : measureId // ignore: cast_nullable_to_non_nullable
as String?,measure: freezed == measure ? _self.measure : measure // ignore: cast_nullable_to_non_nullable
as Measure?,nutrition: freezed == nutrition ? _self.nutrition : nutrition // ignore: cast_nullable_to_non_nullable
as IngredientNutrition?,eaterIds: null == eaterIds ? _self._eaterIds : eaterIds // ignore: cast_nullable_to_non_nullable
as List<String>,portions: freezed == portions ? _self.portions : portions // ignore: cast_nullable_to_non_nullable
as int?,eatenAt: null == eatenAt ? _self._eatenAt : eatenAt // ignore: cast_nullable_to_non_nullable
as Map<String, DateTime>,insteadOf: freezed == insteadOf ? _self.insteadOf : insteadOf // ignore: cast_nullable_to_non_nullable
as String?,had: null == had ? _self._had : had // ignore: cast_nullable_to_non_nullable
as Map<String, PlanEntry>,cooking: freezed == cooking ? _self.cooking : cooking // ignore: cast_nullable_to_non_nullable
as String?,cookedInWeek: freezed == cookedInWeek ? _self.cookedInWeek : cookedInWeek // ignore: cast_nullable_to_non_nullable
as String?,boughtNowhere: null == boughtNowhere ? _self.boughtNowhere : boughtNowhere // ignore: cast_nullable_to_non_nullable
as bool,feastId: freezed == feastId ? _self.feastId : feastId // ignore: cast_nullable_to_non_nullable
as String?,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}


}

/// @nodoc
mixin _$WeekPlan {

 String get id; DateTime get weekStart; String? get label; List<PlanEntry> get entries;
/// Create a copy of WeekPlan
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WeekPlanCopyWith<WeekPlan> get copyWith => _$WeekPlanCopyWithImpl<WeekPlan>(this as WeekPlan, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is WeekPlan&&(identical(other.id, id) || other.id == id)&&(identical(other.weekStart, weekStart) || other.weekStart == weekStart)&&(identical(other.label, label) || other.label == label)&&const DeepCollectionEquality().equals(other.entries, entries));
}


@override
int get hashCode => Object.hash(runtimeType,id,weekStart,label,const DeepCollectionEquality().hash(entries));

@override
String toString() {
  return 'WeekPlan(id: $id, weekStart: $weekStart, label: $label, entries: $entries)';
}


}

/// @nodoc
abstract mixin class $WeekPlanCopyWith<$Res>  {
  factory $WeekPlanCopyWith(WeekPlan value, $Res Function(WeekPlan) _then) = _$WeekPlanCopyWithImpl;
@useResult
$Res call({
 String id, DateTime weekStart, String? label, List<PlanEntry> entries
});




}
/// @nodoc
class _$WeekPlanCopyWithImpl<$Res>
    implements $WeekPlanCopyWith<$Res> {
  _$WeekPlanCopyWithImpl(this._self, this._then);

  final WeekPlan _self;
  final $Res Function(WeekPlan) _then;

/// Create a copy of WeekPlan
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? weekStart = null,Object? label = freezed,Object? entries = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,weekStart: null == weekStart ? _self.weekStart : weekStart // ignore: cast_nullable_to_non_nullable
as DateTime,label: freezed == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String?,entries: null == entries ? _self.entries : entries // ignore: cast_nullable_to_non_nullable
as List<PlanEntry>,
  ));
}

}


/// Adds pattern-matching-related methods to [WeekPlan].
extension WeekPlanPatterns on WeekPlan {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _WeekPlan value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _WeekPlan() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _WeekPlan value)  $default,){
final _that = this;
switch (_that) {
case _WeekPlan():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _WeekPlan value)?  $default,){
final _that = this;
switch (_that) {
case _WeekPlan() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  DateTime weekStart,  String? label,  List<PlanEntry> entries)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _WeekPlan() when $default != null:
return $default(_that.id,_that.weekStart,_that.label,_that.entries);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  DateTime weekStart,  String? label,  List<PlanEntry> entries)  $default,) {final _that = this;
switch (_that) {
case _WeekPlan():
return $default(_that.id,_that.weekStart,_that.label,_that.entries);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  DateTime weekStart,  String? label,  List<PlanEntry> entries)?  $default,) {final _that = this;
switch (_that) {
case _WeekPlan() when $default != null:
return $default(_that.id,_that.weekStart,_that.label,_that.entries);case _:
  return null;

}
}

}

/// @nodoc


class _WeekPlan extends WeekPlan {
  const _WeekPlan({required this.id, required this.weekStart, this.label, final  List<PlanEntry> entries = const <PlanEntry>[]}): _entries = entries,super._();
  

@override final  String id;
@override final  DateTime weekStart;
@override final  String? label;
 final  List<PlanEntry> _entries;
@override@JsonKey() List<PlanEntry> get entries {
  if (_entries is EqualUnmodifiableListView) return _entries;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_entries);
}


/// Create a copy of WeekPlan
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$WeekPlanCopyWith<_WeekPlan> get copyWith => __$WeekPlanCopyWithImpl<_WeekPlan>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _WeekPlan&&(identical(other.id, id) || other.id == id)&&(identical(other.weekStart, weekStart) || other.weekStart == weekStart)&&(identical(other.label, label) || other.label == label)&&const DeepCollectionEquality().equals(other._entries, _entries));
}


@override
int get hashCode => Object.hash(runtimeType,id,weekStart,label,const DeepCollectionEquality().hash(_entries));

@override
String toString() {
  return 'WeekPlan(id: $id, weekStart: $weekStart, label: $label, entries: $entries)';
}


}

/// @nodoc
abstract mixin class _$WeekPlanCopyWith<$Res> implements $WeekPlanCopyWith<$Res> {
  factory _$WeekPlanCopyWith(_WeekPlan value, $Res Function(_WeekPlan) _then) = __$WeekPlanCopyWithImpl;
@override @useResult
$Res call({
 String id, DateTime weekStart, String? label, List<PlanEntry> entries
});




}
/// @nodoc
class __$WeekPlanCopyWithImpl<$Res>
    implements _$WeekPlanCopyWith<$Res> {
  __$WeekPlanCopyWithImpl(this._self, this._then);

  final _WeekPlan _self;
  final $Res Function(_WeekPlan) _then;

/// Create a copy of WeekPlan
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? weekStart = null,Object? label = freezed,Object? entries = null,}) {
  return _then(_WeekPlan(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,weekStart: null == weekStart ? _self.weekStart : weekStart // ignore: cast_nullable_to_non_nullable
as DateTime,label: freezed == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String?,entries: null == entries ? _self._entries : entries // ignore: cast_nullable_to_non_nullable
as List<PlanEntry>,
  ));
}


}

// dart format on

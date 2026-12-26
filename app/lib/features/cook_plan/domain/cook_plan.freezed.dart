// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'cook_plan.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$CoveredMeal {

 int get dayOfWeek; String get mealSlot; double get portions;/// The planned meal this is, where it came from one.
 String? get entryId;/// The shares of its eaters who said they ate it — the rest is left
/// over. Never more than [portions].
 double get eatenPortions;
/// Create a copy of CoveredMeal
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CoveredMealCopyWith<CoveredMeal> get copyWith => _$CoveredMealCopyWithImpl<CoveredMeal>(this as CoveredMeal, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CoveredMeal&&(identical(other.dayOfWeek, dayOfWeek) || other.dayOfWeek == dayOfWeek)&&(identical(other.mealSlot, mealSlot) || other.mealSlot == mealSlot)&&(identical(other.portions, portions) || other.portions == portions)&&(identical(other.entryId, entryId) || other.entryId == entryId)&&(identical(other.eatenPortions, eatenPortions) || other.eatenPortions == eatenPortions));
}


@override
int get hashCode => Object.hash(runtimeType,dayOfWeek,mealSlot,portions,entryId,eatenPortions);

@override
String toString() {
  return 'CoveredMeal(dayOfWeek: $dayOfWeek, mealSlot: $mealSlot, portions: $portions, entryId: $entryId, eatenPortions: $eatenPortions)';
}


}

/// @nodoc
abstract mixin class $CoveredMealCopyWith<$Res>  {
  factory $CoveredMealCopyWith(CoveredMeal value, $Res Function(CoveredMeal) _then) = _$CoveredMealCopyWithImpl;
@useResult
$Res call({
 int dayOfWeek, String mealSlot, double portions, String? entryId, double eatenPortions
});




}
/// @nodoc
class _$CoveredMealCopyWithImpl<$Res>
    implements $CoveredMealCopyWith<$Res> {
  _$CoveredMealCopyWithImpl(this._self, this._then);

  final CoveredMeal _self;
  final $Res Function(CoveredMeal) _then;

/// Create a copy of CoveredMeal
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? dayOfWeek = null,Object? mealSlot = null,Object? portions = null,Object? entryId = freezed,Object? eatenPortions = null,}) {
  return _then(_self.copyWith(
dayOfWeek: null == dayOfWeek ? _self.dayOfWeek : dayOfWeek // ignore: cast_nullable_to_non_nullable
as int,mealSlot: null == mealSlot ? _self.mealSlot : mealSlot // ignore: cast_nullable_to_non_nullable
as String,portions: null == portions ? _self.portions : portions // ignore: cast_nullable_to_non_nullable
as double,entryId: freezed == entryId ? _self.entryId : entryId // ignore: cast_nullable_to_non_nullable
as String?,eatenPortions: null == eatenPortions ? _self.eatenPortions : eatenPortions // ignore: cast_nullable_to_non_nullable
as double,
  ));
}

}


/// Adds pattern-matching-related methods to [CoveredMeal].
extension CoveredMealPatterns on CoveredMeal {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CoveredMeal value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CoveredMeal() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CoveredMeal value)  $default,){
final _that = this;
switch (_that) {
case _CoveredMeal():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CoveredMeal value)?  $default,){
final _that = this;
switch (_that) {
case _CoveredMeal() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int dayOfWeek,  String mealSlot,  double portions,  String? entryId,  double eatenPortions)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CoveredMeal() when $default != null:
return $default(_that.dayOfWeek,_that.mealSlot,_that.portions,_that.entryId,_that.eatenPortions);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int dayOfWeek,  String mealSlot,  double portions,  String? entryId,  double eatenPortions)  $default,) {final _that = this;
switch (_that) {
case _CoveredMeal():
return $default(_that.dayOfWeek,_that.mealSlot,_that.portions,_that.entryId,_that.eatenPortions);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int dayOfWeek,  String mealSlot,  double portions,  String? entryId,  double eatenPortions)?  $default,) {final _that = this;
switch (_that) {
case _CoveredMeal() when $default != null:
return $default(_that.dayOfWeek,_that.mealSlot,_that.portions,_that.entryId,_that.eatenPortions);case _:
  return null;

}
}

}

/// @nodoc


class _CoveredMeal implements CoveredMeal {
  const _CoveredMeal({required this.dayOfWeek, required this.mealSlot, required this.portions, this.entryId, this.eatenPortions = 0.0});
  

@override final  int dayOfWeek;
@override final  String mealSlot;
@override final  double portions;
/// The planned meal this is, where it came from one.
@override final  String? entryId;
/// The shares of its eaters who said they ate it — the rest is left
/// over. Never more than [portions].
@override@JsonKey() final  double eatenPortions;

/// Create a copy of CoveredMeal
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CoveredMealCopyWith<_CoveredMeal> get copyWith => __$CoveredMealCopyWithImpl<_CoveredMeal>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _CoveredMeal&&(identical(other.dayOfWeek, dayOfWeek) || other.dayOfWeek == dayOfWeek)&&(identical(other.mealSlot, mealSlot) || other.mealSlot == mealSlot)&&(identical(other.portions, portions) || other.portions == portions)&&(identical(other.entryId, entryId) || other.entryId == entryId)&&(identical(other.eatenPortions, eatenPortions) || other.eatenPortions == eatenPortions));
}


@override
int get hashCode => Object.hash(runtimeType,dayOfWeek,mealSlot,portions,entryId,eatenPortions);

@override
String toString() {
  return 'CoveredMeal(dayOfWeek: $dayOfWeek, mealSlot: $mealSlot, portions: $portions, entryId: $entryId, eatenPortions: $eatenPortions)';
}


}

/// @nodoc
abstract mixin class _$CoveredMealCopyWith<$Res> implements $CoveredMealCopyWith<$Res> {
  factory _$CoveredMealCopyWith(_CoveredMeal value, $Res Function(_CoveredMeal) _then) = __$CoveredMealCopyWithImpl;
@override @useResult
$Res call({
 int dayOfWeek, String mealSlot, double portions, String? entryId, double eatenPortions
});




}
/// @nodoc
class __$CoveredMealCopyWithImpl<$Res>
    implements _$CoveredMealCopyWith<$Res> {
  __$CoveredMealCopyWithImpl(this._self, this._then);

  final _CoveredMeal _self;
  final $Res Function(_CoveredMeal) _then;

/// Create a copy of CoveredMeal
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? dayOfWeek = null,Object? mealSlot = null,Object? portions = null,Object? entryId = freezed,Object? eatenPortions = null,}) {
  return _then(_CoveredMeal(
dayOfWeek: null == dayOfWeek ? _self.dayOfWeek : dayOfWeek // ignore: cast_nullable_to_non_nullable
as int,mealSlot: null == mealSlot ? _self.mealSlot : mealSlot // ignore: cast_nullable_to_non_nullable
as String,portions: null == portions ? _self.portions : portions // ignore: cast_nullable_to_non_nullable
as double,entryId: freezed == entryId ? _self.entryId : entryId // ignore: cast_nullable_to_non_nullable
as String?,eatenPortions: null == eatenPortions ? _self.eatenPortions : eatenPortions // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}

/// @nodoc
mixin _$PlannedCooking {

 String get id; double? get made; bool get wholeBatch; List<CoveredMeal> get meals;
/// Create a copy of PlannedCooking
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PlannedCookingCopyWith<PlannedCooking> get copyWith => _$PlannedCookingCopyWithImpl<PlannedCooking>(this as PlannedCooking, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PlannedCooking&&(identical(other.id, id) || other.id == id)&&(identical(other.made, made) || other.made == made)&&(identical(other.wholeBatch, wholeBatch) || other.wholeBatch == wholeBatch)&&const DeepCollectionEquality().equals(other.meals, meals));
}


@override
int get hashCode => Object.hash(runtimeType,id,made,wholeBatch,const DeepCollectionEquality().hash(meals));

@override
String toString() {
  return 'PlannedCooking(id: $id, made: $made, wholeBatch: $wholeBatch, meals: $meals)';
}


}

/// @nodoc
abstract mixin class $PlannedCookingCopyWith<$Res>  {
  factory $PlannedCookingCopyWith(PlannedCooking value, $Res Function(PlannedCooking) _then) = _$PlannedCookingCopyWithImpl;
@useResult
$Res call({
 String id, double? made, bool wholeBatch, List<CoveredMeal> meals
});




}
/// @nodoc
class _$PlannedCookingCopyWithImpl<$Res>
    implements $PlannedCookingCopyWith<$Res> {
  _$PlannedCookingCopyWithImpl(this._self, this._then);

  final PlannedCooking _self;
  final $Res Function(PlannedCooking) _then;

/// Create a copy of PlannedCooking
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? made = freezed,Object? wholeBatch = null,Object? meals = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,made: freezed == made ? _self.made : made // ignore: cast_nullable_to_non_nullable
as double?,wholeBatch: null == wholeBatch ? _self.wholeBatch : wholeBatch // ignore: cast_nullable_to_non_nullable
as bool,meals: null == meals ? _self.meals : meals // ignore: cast_nullable_to_non_nullable
as List<CoveredMeal>,
  ));
}

}


/// Adds pattern-matching-related methods to [PlannedCooking].
extension PlannedCookingPatterns on PlannedCooking {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PlannedCooking value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PlannedCooking() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PlannedCooking value)  $default,){
final _that = this;
switch (_that) {
case _PlannedCooking():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PlannedCooking value)?  $default,){
final _that = this;
switch (_that) {
case _PlannedCooking() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  double? made,  bool wholeBatch,  List<CoveredMeal> meals)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PlannedCooking() when $default != null:
return $default(_that.id,_that.made,_that.wholeBatch,_that.meals);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  double? made,  bool wholeBatch,  List<CoveredMeal> meals)  $default,) {final _that = this;
switch (_that) {
case _PlannedCooking():
return $default(_that.id,_that.made,_that.wholeBatch,_that.meals);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  double? made,  bool wholeBatch,  List<CoveredMeal> meals)?  $default,) {final _that = this;
switch (_that) {
case _PlannedCooking() when $default != null:
return $default(_that.id,_that.made,_that.wholeBatch,_that.meals);case _:
  return null;

}
}

}

/// @nodoc


class _PlannedCooking implements PlannedCooking {
  const _PlannedCooking({required this.id, this.made, this.wholeBatch = false, final  List<CoveredMeal> meals = const <CoveredMeal>[]}): _meals = meals;
  

@override final  String id;
@override final  double? made;
@override@JsonKey() final  bool wholeBatch;
 final  List<CoveredMeal> _meals;
@override@JsonKey() List<CoveredMeal> get meals {
  if (_meals is EqualUnmodifiableListView) return _meals;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_meals);
}


/// Create a copy of PlannedCooking
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PlannedCookingCopyWith<_PlannedCooking> get copyWith => __$PlannedCookingCopyWithImpl<_PlannedCooking>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _PlannedCooking&&(identical(other.id, id) || other.id == id)&&(identical(other.made, made) || other.made == made)&&(identical(other.wholeBatch, wholeBatch) || other.wholeBatch == wholeBatch)&&const DeepCollectionEquality().equals(other._meals, _meals));
}


@override
int get hashCode => Object.hash(runtimeType,id,made,wholeBatch,const DeepCollectionEquality().hash(_meals));

@override
String toString() {
  return 'PlannedCooking(id: $id, made: $made, wholeBatch: $wholeBatch, meals: $meals)';
}


}

/// @nodoc
abstract mixin class _$PlannedCookingCopyWith<$Res> implements $PlannedCookingCopyWith<$Res> {
  factory _$PlannedCookingCopyWith(_PlannedCooking value, $Res Function(_PlannedCooking) _then) = __$PlannedCookingCopyWithImpl;
@override @useResult
$Res call({
 String id, double? made, bool wholeBatch, List<CoveredMeal> meals
});




}
/// @nodoc
class __$PlannedCookingCopyWithImpl<$Res>
    implements _$PlannedCookingCopyWith<$Res> {
  __$PlannedCookingCopyWithImpl(this._self, this._then);

  final _PlannedCooking _self;
  final $Res Function(_PlannedCooking) _then;

/// Create a copy of PlannedCooking
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? made = freezed,Object? wholeBatch = null,Object? meals = null,}) {
  return _then(_PlannedCooking(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,made: freezed == made ? _self.made : made // ignore: cast_nullable_to_non_nullable
as double?,wholeBatch: null == wholeBatch ? _self.wholeBatch : wholeBatch // ignore: cast_nullable_to_non_nullable
as bool,meals: null == meals ? _self._meals : meals // ignore: cast_nullable_to_non_nullable
as List<CoveredMeal>,
  ));
}


}

/// @nodoc
mixin _$PlannedRecipe {

 String get recipeId; String get title;/// Null when the recipe does not say what it serves: its meals cannot be
/// scaled, so the plan names them as a [MealGap].
 double? get servingsBase;/// Fridge shelf life in days; drives clustering. Null = unknown, taken to
/// be [kAssumedFridgeDays].
 int? get keepsForDays; bool get freezable;/// Freezer shelf life in days (only when [freezable]). Null = no limit.
 int? get freezerDays;/// The week's meals of it not yet in a cooking.
 List<CoveredMeal> get meals;/// The cookings of it bought this week.
 List<PlannedCooking> get cookings;
/// Create a copy of PlannedRecipe
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PlannedRecipeCopyWith<PlannedRecipe> get copyWith => _$PlannedRecipeCopyWithImpl<PlannedRecipe>(this as PlannedRecipe, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PlannedRecipe&&(identical(other.recipeId, recipeId) || other.recipeId == recipeId)&&(identical(other.title, title) || other.title == title)&&(identical(other.servingsBase, servingsBase) || other.servingsBase == servingsBase)&&(identical(other.keepsForDays, keepsForDays) || other.keepsForDays == keepsForDays)&&(identical(other.freezable, freezable) || other.freezable == freezable)&&(identical(other.freezerDays, freezerDays) || other.freezerDays == freezerDays)&&const DeepCollectionEquality().equals(other.meals, meals)&&const DeepCollectionEquality().equals(other.cookings, cookings));
}


@override
int get hashCode => Object.hash(runtimeType,recipeId,title,servingsBase,keepsForDays,freezable,freezerDays,const DeepCollectionEquality().hash(meals),const DeepCollectionEquality().hash(cookings));

@override
String toString() {
  return 'PlannedRecipe(recipeId: $recipeId, title: $title, servingsBase: $servingsBase, keepsForDays: $keepsForDays, freezable: $freezable, freezerDays: $freezerDays, meals: $meals, cookings: $cookings)';
}


}

/// @nodoc
abstract mixin class $PlannedRecipeCopyWith<$Res>  {
  factory $PlannedRecipeCopyWith(PlannedRecipe value, $Res Function(PlannedRecipe) _then) = _$PlannedRecipeCopyWithImpl;
@useResult
$Res call({
 String recipeId, String title, double? servingsBase, int? keepsForDays, bool freezable, int? freezerDays, List<CoveredMeal> meals, List<PlannedCooking> cookings
});




}
/// @nodoc
class _$PlannedRecipeCopyWithImpl<$Res>
    implements $PlannedRecipeCopyWith<$Res> {
  _$PlannedRecipeCopyWithImpl(this._self, this._then);

  final PlannedRecipe _self;
  final $Res Function(PlannedRecipe) _then;

/// Create a copy of PlannedRecipe
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? recipeId = null,Object? title = null,Object? servingsBase = freezed,Object? keepsForDays = freezed,Object? freezable = null,Object? freezerDays = freezed,Object? meals = null,Object? cookings = null,}) {
  return _then(_self.copyWith(
recipeId: null == recipeId ? _self.recipeId : recipeId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,servingsBase: freezed == servingsBase ? _self.servingsBase : servingsBase // ignore: cast_nullable_to_non_nullable
as double?,keepsForDays: freezed == keepsForDays ? _self.keepsForDays : keepsForDays // ignore: cast_nullable_to_non_nullable
as int?,freezable: null == freezable ? _self.freezable : freezable // ignore: cast_nullable_to_non_nullable
as bool,freezerDays: freezed == freezerDays ? _self.freezerDays : freezerDays // ignore: cast_nullable_to_non_nullable
as int?,meals: null == meals ? _self.meals : meals // ignore: cast_nullable_to_non_nullable
as List<CoveredMeal>,cookings: null == cookings ? _self.cookings : cookings // ignore: cast_nullable_to_non_nullable
as List<PlannedCooking>,
  ));
}

}


/// Adds pattern-matching-related methods to [PlannedRecipe].
extension PlannedRecipePatterns on PlannedRecipe {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PlannedRecipe value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PlannedRecipe() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PlannedRecipe value)  $default,){
final _that = this;
switch (_that) {
case _PlannedRecipe():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PlannedRecipe value)?  $default,){
final _that = this;
switch (_that) {
case _PlannedRecipe() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String recipeId,  String title,  double? servingsBase,  int? keepsForDays,  bool freezable,  int? freezerDays,  List<CoveredMeal> meals,  List<PlannedCooking> cookings)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PlannedRecipe() when $default != null:
return $default(_that.recipeId,_that.title,_that.servingsBase,_that.keepsForDays,_that.freezable,_that.freezerDays,_that.meals,_that.cookings);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String recipeId,  String title,  double? servingsBase,  int? keepsForDays,  bool freezable,  int? freezerDays,  List<CoveredMeal> meals,  List<PlannedCooking> cookings)  $default,) {final _that = this;
switch (_that) {
case _PlannedRecipe():
return $default(_that.recipeId,_that.title,_that.servingsBase,_that.keepsForDays,_that.freezable,_that.freezerDays,_that.meals,_that.cookings);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String recipeId,  String title,  double? servingsBase,  int? keepsForDays,  bool freezable,  int? freezerDays,  List<CoveredMeal> meals,  List<PlannedCooking> cookings)?  $default,) {final _that = this;
switch (_that) {
case _PlannedRecipe() when $default != null:
return $default(_that.recipeId,_that.title,_that.servingsBase,_that.keepsForDays,_that.freezable,_that.freezerDays,_that.meals,_that.cookings);case _:
  return null;

}
}

}

/// @nodoc


class _PlannedRecipe implements PlannedRecipe {
  const _PlannedRecipe({required this.recipeId, required this.title, required this.servingsBase, this.keepsForDays, this.freezable = false, this.freezerDays, final  List<CoveredMeal> meals = const <CoveredMeal>[], final  List<PlannedCooking> cookings = const <PlannedCooking>[]}): _meals = meals,_cookings = cookings;
  

@override final  String recipeId;
@override final  String title;
/// Null when the recipe does not say what it serves: its meals cannot be
/// scaled, so the plan names them as a [MealGap].
@override final  double? servingsBase;
/// Fridge shelf life in days; drives clustering. Null = unknown, taken to
/// be [kAssumedFridgeDays].
@override final  int? keepsForDays;
@override@JsonKey() final  bool freezable;
/// Freezer shelf life in days (only when [freezable]). Null = no limit.
@override final  int? freezerDays;
/// The week's meals of it not yet in a cooking.
 final  List<CoveredMeal> _meals;
/// The week's meals of it not yet in a cooking.
@override@JsonKey() List<CoveredMeal> get meals {
  if (_meals is EqualUnmodifiableListView) return _meals;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_meals);
}

/// The cookings of it bought this week.
 final  List<PlannedCooking> _cookings;
/// The cookings of it bought this week.
@override@JsonKey() List<PlannedCooking> get cookings {
  if (_cookings is EqualUnmodifiableListView) return _cookings;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_cookings);
}


/// Create a copy of PlannedRecipe
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PlannedRecipeCopyWith<_PlannedRecipe> get copyWith => __$PlannedRecipeCopyWithImpl<_PlannedRecipe>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _PlannedRecipe&&(identical(other.recipeId, recipeId) || other.recipeId == recipeId)&&(identical(other.title, title) || other.title == title)&&(identical(other.servingsBase, servingsBase) || other.servingsBase == servingsBase)&&(identical(other.keepsForDays, keepsForDays) || other.keepsForDays == keepsForDays)&&(identical(other.freezable, freezable) || other.freezable == freezable)&&(identical(other.freezerDays, freezerDays) || other.freezerDays == freezerDays)&&const DeepCollectionEquality().equals(other._meals, _meals)&&const DeepCollectionEquality().equals(other._cookings, _cookings));
}


@override
int get hashCode => Object.hash(runtimeType,recipeId,title,servingsBase,keepsForDays,freezable,freezerDays,const DeepCollectionEquality().hash(_meals),const DeepCollectionEquality().hash(_cookings));

@override
String toString() {
  return 'PlannedRecipe(recipeId: $recipeId, title: $title, servingsBase: $servingsBase, keepsForDays: $keepsForDays, freezable: $freezable, freezerDays: $freezerDays, meals: $meals, cookings: $cookings)';
}


}

/// @nodoc
abstract mixin class _$PlannedRecipeCopyWith<$Res> implements $PlannedRecipeCopyWith<$Res> {
  factory _$PlannedRecipeCopyWith(_PlannedRecipe value, $Res Function(_PlannedRecipe) _then) = __$PlannedRecipeCopyWithImpl;
@override @useResult
$Res call({
 String recipeId, String title, double? servingsBase, int? keepsForDays, bool freezable, int? freezerDays, List<CoveredMeal> meals, List<PlannedCooking> cookings
});




}
/// @nodoc
class __$PlannedRecipeCopyWithImpl<$Res>
    implements _$PlannedRecipeCopyWith<$Res> {
  __$PlannedRecipeCopyWithImpl(this._self, this._then);

  final _PlannedRecipe _self;
  final $Res Function(_PlannedRecipe) _then;

/// Create a copy of PlannedRecipe
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? recipeId = null,Object? title = null,Object? servingsBase = freezed,Object? keepsForDays = freezed,Object? freezable = null,Object? freezerDays = freezed,Object? meals = null,Object? cookings = null,}) {
  return _then(_PlannedRecipe(
recipeId: null == recipeId ? _self.recipeId : recipeId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,servingsBase: freezed == servingsBase ? _self.servingsBase : servingsBase // ignore: cast_nullable_to_non_nullable
as double?,keepsForDays: freezed == keepsForDays ? _self.keepsForDays : keepsForDays // ignore: cast_nullable_to_non_nullable
as int?,freezable: null == freezable ? _self.freezable : freezable // ignore: cast_nullable_to_non_nullable
as bool,freezerDays: freezed == freezerDays ? _self.freezerDays : freezerDays // ignore: cast_nullable_to_non_nullable
as int?,meals: null == meals ? _self._meals : meals // ignore: cast_nullable_to_non_nullable
as List<CoveredMeal>,cookings: null == cookings ? _self._cookings : cookings // ignore: cast_nullable_to_non_nullable
as List<PlannedCooking>,
  ));
}


}

/// @nodoc
mixin _$ComponentDemand {

 String get parentRecipeId; String get parentTitle;/// The demanding parent session's cook day (0..6 from the week's first
/// day): the day this batch must be ready by.
 int get cookDay;/// Batches of the sub-recipe, already multiplied through the parent
/// session's own scale factor.
 double get batches; String? get via;/// What the demanding line printed, unscaled.
 double? get quantity;/// The target's own word the demanding line was said in, whole so a card
/// can print what one of it comes to. Null when the line named no word or
/// the target no longer has it.
 RecipeMeasure? get measure;
/// Create a copy of ComponentDemand
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ComponentDemandCopyWith<ComponentDemand> get copyWith => _$ComponentDemandCopyWithImpl<ComponentDemand>(this as ComponentDemand, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ComponentDemand&&(identical(other.parentRecipeId, parentRecipeId) || other.parentRecipeId == parentRecipeId)&&(identical(other.parentTitle, parentTitle) || other.parentTitle == parentTitle)&&(identical(other.cookDay, cookDay) || other.cookDay == cookDay)&&(identical(other.batches, batches) || other.batches == batches)&&(identical(other.via, via) || other.via == via)&&(identical(other.quantity, quantity) || other.quantity == quantity)&&(identical(other.measure, measure) || other.measure == measure));
}


@override
int get hashCode => Object.hash(runtimeType,parentRecipeId,parentTitle,cookDay,batches,via,quantity,measure);

@override
String toString() {
  return 'ComponentDemand(parentRecipeId: $parentRecipeId, parentTitle: $parentTitle, cookDay: $cookDay, batches: $batches, via: $via, quantity: $quantity, measure: $measure)';
}


}

/// @nodoc
abstract mixin class $ComponentDemandCopyWith<$Res>  {
  factory $ComponentDemandCopyWith(ComponentDemand value, $Res Function(ComponentDemand) _then) = _$ComponentDemandCopyWithImpl;
@useResult
$Res call({
 String parentRecipeId, String parentTitle, int cookDay, double batches, String? via, double? quantity, RecipeMeasure? measure
});




}
/// @nodoc
class _$ComponentDemandCopyWithImpl<$Res>
    implements $ComponentDemandCopyWith<$Res> {
  _$ComponentDemandCopyWithImpl(this._self, this._then);

  final ComponentDemand _self;
  final $Res Function(ComponentDemand) _then;

/// Create a copy of ComponentDemand
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? parentRecipeId = null,Object? parentTitle = null,Object? cookDay = null,Object? batches = null,Object? via = freezed,Object? quantity = freezed,Object? measure = freezed,}) {
  return _then(_self.copyWith(
parentRecipeId: null == parentRecipeId ? _self.parentRecipeId : parentRecipeId // ignore: cast_nullable_to_non_nullable
as String,parentTitle: null == parentTitle ? _self.parentTitle : parentTitle // ignore: cast_nullable_to_non_nullable
as String,cookDay: null == cookDay ? _self.cookDay : cookDay // ignore: cast_nullable_to_non_nullable
as int,batches: null == batches ? _self.batches : batches // ignore: cast_nullable_to_non_nullable
as double,via: freezed == via ? _self.via : via // ignore: cast_nullable_to_non_nullable
as String?,quantity: freezed == quantity ? _self.quantity : quantity // ignore: cast_nullable_to_non_nullable
as double?,measure: freezed == measure ? _self.measure : measure // ignore: cast_nullable_to_non_nullable
as RecipeMeasure?,
  ));
}

}


/// Adds pattern-matching-related methods to [ComponentDemand].
extension ComponentDemandPatterns on ComponentDemand {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ComponentDemand value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ComponentDemand() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ComponentDemand value)  $default,){
final _that = this;
switch (_that) {
case _ComponentDemand():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ComponentDemand value)?  $default,){
final _that = this;
switch (_that) {
case _ComponentDemand() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String parentRecipeId,  String parentTitle,  int cookDay,  double batches,  String? via,  double? quantity,  RecipeMeasure? measure)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ComponentDemand() when $default != null:
return $default(_that.parentRecipeId,_that.parentTitle,_that.cookDay,_that.batches,_that.via,_that.quantity,_that.measure);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String parentRecipeId,  String parentTitle,  int cookDay,  double batches,  String? via,  double? quantity,  RecipeMeasure? measure)  $default,) {final _that = this;
switch (_that) {
case _ComponentDemand():
return $default(_that.parentRecipeId,_that.parentTitle,_that.cookDay,_that.batches,_that.via,_that.quantity,_that.measure);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String parentRecipeId,  String parentTitle,  int cookDay,  double batches,  String? via,  double? quantity,  RecipeMeasure? measure)?  $default,) {final _that = this;
switch (_that) {
case _ComponentDemand() when $default != null:
return $default(_that.parentRecipeId,_that.parentTitle,_that.cookDay,_that.batches,_that.via,_that.quantity,_that.measure);case _:
  return null;

}
}

}

/// @nodoc


class _ComponentDemand extends ComponentDemand {
  const _ComponentDemand({required this.parentRecipeId, required this.parentTitle, required this.cookDay, required this.batches, this.via, this.quantity, this.measure}): super._();
  

@override final  String parentRecipeId;
@override final  String parentTitle;
/// The demanding parent session's cook day (0..6 from the week's first
/// day): the day this batch must be ready by.
@override final  int cookDay;
/// Batches of the sub-recipe, already multiplied through the parent
/// session's own scale factor.
@override final  double batches;
@override final  String? via;
/// What the demanding line printed, unscaled.
@override final  double? quantity;
/// The target's own word the demanding line was said in, whole so a card
/// can print what one of it comes to. Null when the line named no word or
/// the target no longer has it.
@override final  RecipeMeasure? measure;

/// Create a copy of ComponentDemand
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ComponentDemandCopyWith<_ComponentDemand> get copyWith => __$ComponentDemandCopyWithImpl<_ComponentDemand>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _ComponentDemand&&(identical(other.parentRecipeId, parentRecipeId) || other.parentRecipeId == parentRecipeId)&&(identical(other.parentTitle, parentTitle) || other.parentTitle == parentTitle)&&(identical(other.cookDay, cookDay) || other.cookDay == cookDay)&&(identical(other.batches, batches) || other.batches == batches)&&(identical(other.via, via) || other.via == via)&&(identical(other.quantity, quantity) || other.quantity == quantity)&&(identical(other.measure, measure) || other.measure == measure));
}


@override
int get hashCode => Object.hash(runtimeType,parentRecipeId,parentTitle,cookDay,batches,via,quantity,measure);

@override
String toString() {
  return 'ComponentDemand(parentRecipeId: $parentRecipeId, parentTitle: $parentTitle, cookDay: $cookDay, batches: $batches, via: $via, quantity: $quantity, measure: $measure)';
}


}

/// @nodoc
abstract mixin class _$ComponentDemandCopyWith<$Res> implements $ComponentDemandCopyWith<$Res> {
  factory _$ComponentDemandCopyWith(_ComponentDemand value, $Res Function(_ComponentDemand) _then) = __$ComponentDemandCopyWithImpl;
@override @useResult
$Res call({
 String parentRecipeId, String parentTitle, int cookDay, double batches, String? via, double? quantity, RecipeMeasure? measure
});




}
/// @nodoc
class __$ComponentDemandCopyWithImpl<$Res>
    implements _$ComponentDemandCopyWith<$Res> {
  __$ComponentDemandCopyWithImpl(this._self, this._then);

  final _ComponentDemand _self;
  final $Res Function(_ComponentDemand) _then;

/// Create a copy of ComponentDemand
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? parentRecipeId = null,Object? parentTitle = null,Object? cookDay = null,Object? batches = null,Object? via = freezed,Object? quantity = freezed,Object? measure = freezed,}) {
  return _then(_ComponentDemand(
parentRecipeId: null == parentRecipeId ? _self.parentRecipeId : parentRecipeId // ignore: cast_nullable_to_non_nullable
as String,parentTitle: null == parentTitle ? _self.parentTitle : parentTitle // ignore: cast_nullable_to_non_nullable
as String,cookDay: null == cookDay ? _self.cookDay : cookDay // ignore: cast_nullable_to_non_nullable
as int,batches: null == batches ? _self.batches : batches // ignore: cast_nullable_to_non_nullable
as double,via: freezed == via ? _self.via : via // ignore: cast_nullable_to_non_nullable
as String?,quantity: freezed == quantity ? _self.quantity : quantity // ignore: cast_nullable_to_non_nullable
as double?,measure: freezed == measure ? _self.measure : measure // ignore: cast_nullable_to_non_nullable
as RecipeMeasure?,
  ));
}


}

/// @nodoc
mixin _$CookSession {

 String get recipeId; String get recipeTitle;/// Null when the recipe does not say what it serves. Then only a component
/// session, which counts batches, or a pot an earlier week bought.
 double? get servingsBase; int get cookDay; int? get keepsForDays; bool get freezable; int? get freezerDays;/// The meals this batch covers, ascending by day (may include repeats on a
/// day — e.g. a lunch and a dinner of the same dish).
 List<CoveredMeal> get covers;/// The component demands this batch answers. Non-empty exactly
/// for a component session.
 List<ComponentDemand> get demands;/// The cooking this batch is (`cooking.id`); null for meals not yet in
/// one, grouped by shelf life.
 String? get cookingId;/// What the cooking made, fixed at its first tick; null while it is the
/// live sum of [covers].
 double? get made;/// Whether the cook chose the whole batch: [totalPortions] rounds up to
/// whole batches, and the spare is made, bought and left over.
 bool get wholeBatch;/// The batch made ahead this session is (`made_batch.id`), and how many
/// batches it makes; both null for every other session.
 String? get madeBatchId; double? get aheadBatches;/// The lines of this batch, and of its sub-recipes, taken from a jar
/// already made: nothing to cook or buy.
 List<JarUse> get fromJars;
/// Create a copy of CookSession
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CookSessionCopyWith<CookSession> get copyWith => _$CookSessionCopyWithImpl<CookSession>(this as CookSession, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CookSession&&(identical(other.recipeId, recipeId) || other.recipeId == recipeId)&&(identical(other.recipeTitle, recipeTitle) || other.recipeTitle == recipeTitle)&&(identical(other.servingsBase, servingsBase) || other.servingsBase == servingsBase)&&(identical(other.cookDay, cookDay) || other.cookDay == cookDay)&&(identical(other.keepsForDays, keepsForDays) || other.keepsForDays == keepsForDays)&&(identical(other.freezable, freezable) || other.freezable == freezable)&&(identical(other.freezerDays, freezerDays) || other.freezerDays == freezerDays)&&const DeepCollectionEquality().equals(other.covers, covers)&&const DeepCollectionEquality().equals(other.demands, demands)&&(identical(other.cookingId, cookingId) || other.cookingId == cookingId)&&(identical(other.made, made) || other.made == made)&&(identical(other.wholeBatch, wholeBatch) || other.wholeBatch == wholeBatch)&&(identical(other.madeBatchId, madeBatchId) || other.madeBatchId == madeBatchId)&&(identical(other.aheadBatches, aheadBatches) || other.aheadBatches == aheadBatches)&&const DeepCollectionEquality().equals(other.fromJars, fromJars));
}


@override
int get hashCode => Object.hash(runtimeType,recipeId,recipeTitle,servingsBase,cookDay,keepsForDays,freezable,freezerDays,const DeepCollectionEquality().hash(covers),const DeepCollectionEquality().hash(demands),cookingId,made,wholeBatch,madeBatchId,aheadBatches,const DeepCollectionEquality().hash(fromJars));

@override
String toString() {
  return 'CookSession(recipeId: $recipeId, recipeTitle: $recipeTitle, servingsBase: $servingsBase, cookDay: $cookDay, keepsForDays: $keepsForDays, freezable: $freezable, freezerDays: $freezerDays, covers: $covers, demands: $demands, cookingId: $cookingId, made: $made, wholeBatch: $wholeBatch, madeBatchId: $madeBatchId, aheadBatches: $aheadBatches, fromJars: $fromJars)';
}


}

/// @nodoc
abstract mixin class $CookSessionCopyWith<$Res>  {
  factory $CookSessionCopyWith(CookSession value, $Res Function(CookSession) _then) = _$CookSessionCopyWithImpl;
@useResult
$Res call({
 String recipeId, String recipeTitle, double? servingsBase, int cookDay, int? keepsForDays, bool freezable, int? freezerDays, List<CoveredMeal> covers, List<ComponentDemand> demands, String? cookingId, double? made, bool wholeBatch, String? madeBatchId, double? aheadBatches, List<JarUse> fromJars
});




}
/// @nodoc
class _$CookSessionCopyWithImpl<$Res>
    implements $CookSessionCopyWith<$Res> {
  _$CookSessionCopyWithImpl(this._self, this._then);

  final CookSession _self;
  final $Res Function(CookSession) _then;

/// Create a copy of CookSession
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? recipeId = null,Object? recipeTitle = null,Object? servingsBase = freezed,Object? cookDay = null,Object? keepsForDays = freezed,Object? freezable = null,Object? freezerDays = freezed,Object? covers = null,Object? demands = null,Object? cookingId = freezed,Object? made = freezed,Object? wholeBatch = null,Object? madeBatchId = freezed,Object? aheadBatches = freezed,Object? fromJars = null,}) {
  return _then(_self.copyWith(
recipeId: null == recipeId ? _self.recipeId : recipeId // ignore: cast_nullable_to_non_nullable
as String,recipeTitle: null == recipeTitle ? _self.recipeTitle : recipeTitle // ignore: cast_nullable_to_non_nullable
as String,servingsBase: freezed == servingsBase ? _self.servingsBase : servingsBase // ignore: cast_nullable_to_non_nullable
as double?,cookDay: null == cookDay ? _self.cookDay : cookDay // ignore: cast_nullable_to_non_nullable
as int,keepsForDays: freezed == keepsForDays ? _self.keepsForDays : keepsForDays // ignore: cast_nullable_to_non_nullable
as int?,freezable: null == freezable ? _self.freezable : freezable // ignore: cast_nullable_to_non_nullable
as bool,freezerDays: freezed == freezerDays ? _self.freezerDays : freezerDays // ignore: cast_nullable_to_non_nullable
as int?,covers: null == covers ? _self.covers : covers // ignore: cast_nullable_to_non_nullable
as List<CoveredMeal>,demands: null == demands ? _self.demands : demands // ignore: cast_nullable_to_non_nullable
as List<ComponentDemand>,cookingId: freezed == cookingId ? _self.cookingId : cookingId // ignore: cast_nullable_to_non_nullable
as String?,made: freezed == made ? _self.made : made // ignore: cast_nullable_to_non_nullable
as double?,wholeBatch: null == wholeBatch ? _self.wholeBatch : wholeBatch // ignore: cast_nullable_to_non_nullable
as bool,madeBatchId: freezed == madeBatchId ? _self.madeBatchId : madeBatchId // ignore: cast_nullable_to_non_nullable
as String?,aheadBatches: freezed == aheadBatches ? _self.aheadBatches : aheadBatches // ignore: cast_nullable_to_non_nullable
as double?,fromJars: null == fromJars ? _self.fromJars : fromJars // ignore: cast_nullable_to_non_nullable
as List<JarUse>,
  ));
}

}


/// Adds pattern-matching-related methods to [CookSession].
extension CookSessionPatterns on CookSession {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CookSession value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CookSession() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CookSession value)  $default,){
final _that = this;
switch (_that) {
case _CookSession():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CookSession value)?  $default,){
final _that = this;
switch (_that) {
case _CookSession() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String recipeId,  String recipeTitle,  double? servingsBase,  int cookDay,  int? keepsForDays,  bool freezable,  int? freezerDays,  List<CoveredMeal> covers,  List<ComponentDemand> demands,  String? cookingId,  double? made,  bool wholeBatch,  String? madeBatchId,  double? aheadBatches,  List<JarUse> fromJars)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CookSession() when $default != null:
return $default(_that.recipeId,_that.recipeTitle,_that.servingsBase,_that.cookDay,_that.keepsForDays,_that.freezable,_that.freezerDays,_that.covers,_that.demands,_that.cookingId,_that.made,_that.wholeBatch,_that.madeBatchId,_that.aheadBatches,_that.fromJars);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String recipeId,  String recipeTitle,  double? servingsBase,  int cookDay,  int? keepsForDays,  bool freezable,  int? freezerDays,  List<CoveredMeal> covers,  List<ComponentDemand> demands,  String? cookingId,  double? made,  bool wholeBatch,  String? madeBatchId,  double? aheadBatches,  List<JarUse> fromJars)  $default,) {final _that = this;
switch (_that) {
case _CookSession():
return $default(_that.recipeId,_that.recipeTitle,_that.servingsBase,_that.cookDay,_that.keepsForDays,_that.freezable,_that.freezerDays,_that.covers,_that.demands,_that.cookingId,_that.made,_that.wholeBatch,_that.madeBatchId,_that.aheadBatches,_that.fromJars);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String recipeId,  String recipeTitle,  double? servingsBase,  int cookDay,  int? keepsForDays,  bool freezable,  int? freezerDays,  List<CoveredMeal> covers,  List<ComponentDemand> demands,  String? cookingId,  double? made,  bool wholeBatch,  String? madeBatchId,  double? aheadBatches,  List<JarUse> fromJars)?  $default,) {final _that = this;
switch (_that) {
case _CookSession() when $default != null:
return $default(_that.recipeId,_that.recipeTitle,_that.servingsBase,_that.cookDay,_that.keepsForDays,_that.freezable,_that.freezerDays,_that.covers,_that.demands,_that.cookingId,_that.made,_that.wholeBatch,_that.madeBatchId,_that.aheadBatches,_that.fromJars);case _:
  return null;

}
}

}

/// @nodoc


class _CookSession extends CookSession {
  const _CookSession({required this.recipeId, required this.recipeTitle, required this.servingsBase, required this.cookDay, this.keepsForDays, this.freezable = false, this.freezerDays, final  List<CoveredMeal> covers = const <CoveredMeal>[], final  List<ComponentDemand> demands = const <ComponentDemand>[], this.cookingId, this.made, this.wholeBatch = false, this.madeBatchId, this.aheadBatches, final  List<JarUse> fromJars = const <JarUse>[]}): _covers = covers,_demands = demands,_fromJars = fromJars,super._();
  

@override final  String recipeId;
@override final  String recipeTitle;
/// Null when the recipe does not say what it serves. Then only a component
/// session, which counts batches, or a pot an earlier week bought.
@override final  double? servingsBase;
@override final  int cookDay;
@override final  int? keepsForDays;
@override@JsonKey() final  bool freezable;
@override final  int? freezerDays;
/// The meals this batch covers, ascending by day (may include repeats on a
/// day — e.g. a lunch and a dinner of the same dish).
 final  List<CoveredMeal> _covers;
/// The meals this batch covers, ascending by day (may include repeats on a
/// day — e.g. a lunch and a dinner of the same dish).
@override@JsonKey() List<CoveredMeal> get covers {
  if (_covers is EqualUnmodifiableListView) return _covers;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_covers);
}

/// The component demands this batch answers. Non-empty exactly
/// for a component session.
 final  List<ComponentDemand> _demands;
/// The component demands this batch answers. Non-empty exactly
/// for a component session.
@override@JsonKey() List<ComponentDemand> get demands {
  if (_demands is EqualUnmodifiableListView) return _demands;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_demands);
}

/// The cooking this batch is (`cooking.id`); null for meals not yet in
/// one, grouped by shelf life.
@override final  String? cookingId;
/// What the cooking made, fixed at its first tick; null while it is the
/// live sum of [covers].
@override final  double? made;
/// Whether the cook chose the whole batch: [totalPortions] rounds up to
/// whole batches, and the spare is made, bought and left over.
@override@JsonKey() final  bool wholeBatch;
/// The batch made ahead this session is (`made_batch.id`), and how many
/// batches it makes; both null for every other session.
@override final  String? madeBatchId;
@override final  double? aheadBatches;
/// The lines of this batch, and of its sub-recipes, taken from a jar
/// already made: nothing to cook or buy.
 final  List<JarUse> _fromJars;
/// The lines of this batch, and of its sub-recipes, taken from a jar
/// already made: nothing to cook or buy.
@override@JsonKey() List<JarUse> get fromJars {
  if (_fromJars is EqualUnmodifiableListView) return _fromJars;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_fromJars);
}


/// Create a copy of CookSession
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CookSessionCopyWith<_CookSession> get copyWith => __$CookSessionCopyWithImpl<_CookSession>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _CookSession&&(identical(other.recipeId, recipeId) || other.recipeId == recipeId)&&(identical(other.recipeTitle, recipeTitle) || other.recipeTitle == recipeTitle)&&(identical(other.servingsBase, servingsBase) || other.servingsBase == servingsBase)&&(identical(other.cookDay, cookDay) || other.cookDay == cookDay)&&(identical(other.keepsForDays, keepsForDays) || other.keepsForDays == keepsForDays)&&(identical(other.freezable, freezable) || other.freezable == freezable)&&(identical(other.freezerDays, freezerDays) || other.freezerDays == freezerDays)&&const DeepCollectionEquality().equals(other._covers, _covers)&&const DeepCollectionEquality().equals(other._demands, _demands)&&(identical(other.cookingId, cookingId) || other.cookingId == cookingId)&&(identical(other.made, made) || other.made == made)&&(identical(other.wholeBatch, wholeBatch) || other.wholeBatch == wholeBatch)&&(identical(other.madeBatchId, madeBatchId) || other.madeBatchId == madeBatchId)&&(identical(other.aheadBatches, aheadBatches) || other.aheadBatches == aheadBatches)&&const DeepCollectionEquality().equals(other._fromJars, _fromJars));
}


@override
int get hashCode => Object.hash(runtimeType,recipeId,recipeTitle,servingsBase,cookDay,keepsForDays,freezable,freezerDays,const DeepCollectionEquality().hash(_covers),const DeepCollectionEquality().hash(_demands),cookingId,made,wholeBatch,madeBatchId,aheadBatches,const DeepCollectionEquality().hash(_fromJars));

@override
String toString() {
  return 'CookSession(recipeId: $recipeId, recipeTitle: $recipeTitle, servingsBase: $servingsBase, cookDay: $cookDay, keepsForDays: $keepsForDays, freezable: $freezable, freezerDays: $freezerDays, covers: $covers, demands: $demands, cookingId: $cookingId, made: $made, wholeBatch: $wholeBatch, madeBatchId: $madeBatchId, aheadBatches: $aheadBatches, fromJars: $fromJars)';
}


}

/// @nodoc
abstract mixin class _$CookSessionCopyWith<$Res> implements $CookSessionCopyWith<$Res> {
  factory _$CookSessionCopyWith(_CookSession value, $Res Function(_CookSession) _then) = __$CookSessionCopyWithImpl;
@override @useResult
$Res call({
 String recipeId, String recipeTitle, double? servingsBase, int cookDay, int? keepsForDays, bool freezable, int? freezerDays, List<CoveredMeal> covers, List<ComponentDemand> demands, String? cookingId, double? made, bool wholeBatch, String? madeBatchId, double? aheadBatches, List<JarUse> fromJars
});




}
/// @nodoc
class __$CookSessionCopyWithImpl<$Res>
    implements _$CookSessionCopyWith<$Res> {
  __$CookSessionCopyWithImpl(this._self, this._then);

  final _CookSession _self;
  final $Res Function(_CookSession) _then;

/// Create a copy of CookSession
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? recipeId = null,Object? recipeTitle = null,Object? servingsBase = freezed,Object? cookDay = null,Object? keepsForDays = freezed,Object? freezable = null,Object? freezerDays = freezed,Object? covers = null,Object? demands = null,Object? cookingId = freezed,Object? made = freezed,Object? wholeBatch = null,Object? madeBatchId = freezed,Object? aheadBatches = freezed,Object? fromJars = null,}) {
  return _then(_CookSession(
recipeId: null == recipeId ? _self.recipeId : recipeId // ignore: cast_nullable_to_non_nullable
as String,recipeTitle: null == recipeTitle ? _self.recipeTitle : recipeTitle // ignore: cast_nullable_to_non_nullable
as String,servingsBase: freezed == servingsBase ? _self.servingsBase : servingsBase // ignore: cast_nullable_to_non_nullable
as double?,cookDay: null == cookDay ? _self.cookDay : cookDay // ignore: cast_nullable_to_non_nullable
as int,keepsForDays: freezed == keepsForDays ? _self.keepsForDays : keepsForDays // ignore: cast_nullable_to_non_nullable
as int?,freezable: null == freezable ? _self.freezable : freezable // ignore: cast_nullable_to_non_nullable
as bool,freezerDays: freezed == freezerDays ? _self.freezerDays : freezerDays // ignore: cast_nullable_to_non_nullable
as int?,covers: null == covers ? _self._covers : covers // ignore: cast_nullable_to_non_nullable
as List<CoveredMeal>,demands: null == demands ? _self._demands : demands // ignore: cast_nullable_to_non_nullable
as List<ComponentDemand>,cookingId: freezed == cookingId ? _self.cookingId : cookingId // ignore: cast_nullable_to_non_nullable
as String?,made: freezed == made ? _self.made : made // ignore: cast_nullable_to_non_nullable
as double?,wholeBatch: null == wholeBatch ? _self.wholeBatch : wholeBatch // ignore: cast_nullable_to_non_nullable
as bool,madeBatchId: freezed == madeBatchId ? _self.madeBatchId : madeBatchId // ignore: cast_nullable_to_non_nullable
as String?,aheadBatches: freezed == aheadBatches ? _self.aheadBatches : aheadBatches // ignore: cast_nullable_to_non_nullable
as double?,fromJars: null == fromJars ? _self._fromJars : fromJars // ignore: cast_nullable_to_non_nullable
as List<JarUse>,
  ));
}


}

/// @nodoc
mixin _$RecipeCookPlan {

 String get recipeId; String get title; double? get servingsBase; int? get keepsForDays; bool get freezable; int? get freezerDays; List<CookSession> get sessions;
/// Create a copy of RecipeCookPlan
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RecipeCookPlanCopyWith<RecipeCookPlan> get copyWith => _$RecipeCookPlanCopyWithImpl<RecipeCookPlan>(this as RecipeCookPlan, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RecipeCookPlan&&(identical(other.recipeId, recipeId) || other.recipeId == recipeId)&&(identical(other.title, title) || other.title == title)&&(identical(other.servingsBase, servingsBase) || other.servingsBase == servingsBase)&&(identical(other.keepsForDays, keepsForDays) || other.keepsForDays == keepsForDays)&&(identical(other.freezable, freezable) || other.freezable == freezable)&&(identical(other.freezerDays, freezerDays) || other.freezerDays == freezerDays)&&const DeepCollectionEquality().equals(other.sessions, sessions));
}


@override
int get hashCode => Object.hash(runtimeType,recipeId,title,servingsBase,keepsForDays,freezable,freezerDays,const DeepCollectionEquality().hash(sessions));

@override
String toString() {
  return 'RecipeCookPlan(recipeId: $recipeId, title: $title, servingsBase: $servingsBase, keepsForDays: $keepsForDays, freezable: $freezable, freezerDays: $freezerDays, sessions: $sessions)';
}


}

/// @nodoc
abstract mixin class $RecipeCookPlanCopyWith<$Res>  {
  factory $RecipeCookPlanCopyWith(RecipeCookPlan value, $Res Function(RecipeCookPlan) _then) = _$RecipeCookPlanCopyWithImpl;
@useResult
$Res call({
 String recipeId, String title, double? servingsBase, int? keepsForDays, bool freezable, int? freezerDays, List<CookSession> sessions
});




}
/// @nodoc
class _$RecipeCookPlanCopyWithImpl<$Res>
    implements $RecipeCookPlanCopyWith<$Res> {
  _$RecipeCookPlanCopyWithImpl(this._self, this._then);

  final RecipeCookPlan _self;
  final $Res Function(RecipeCookPlan) _then;

/// Create a copy of RecipeCookPlan
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? recipeId = null,Object? title = null,Object? servingsBase = freezed,Object? keepsForDays = freezed,Object? freezable = null,Object? freezerDays = freezed,Object? sessions = null,}) {
  return _then(_self.copyWith(
recipeId: null == recipeId ? _self.recipeId : recipeId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,servingsBase: freezed == servingsBase ? _self.servingsBase : servingsBase // ignore: cast_nullable_to_non_nullable
as double?,keepsForDays: freezed == keepsForDays ? _self.keepsForDays : keepsForDays // ignore: cast_nullable_to_non_nullable
as int?,freezable: null == freezable ? _self.freezable : freezable // ignore: cast_nullable_to_non_nullable
as bool,freezerDays: freezed == freezerDays ? _self.freezerDays : freezerDays // ignore: cast_nullable_to_non_nullable
as int?,sessions: null == sessions ? _self.sessions : sessions // ignore: cast_nullable_to_non_nullable
as List<CookSession>,
  ));
}

}


/// Adds pattern-matching-related methods to [RecipeCookPlan].
extension RecipeCookPlanPatterns on RecipeCookPlan {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _RecipeCookPlan value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _RecipeCookPlan() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _RecipeCookPlan value)  $default,){
final _that = this;
switch (_that) {
case _RecipeCookPlan():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _RecipeCookPlan value)?  $default,){
final _that = this;
switch (_that) {
case _RecipeCookPlan() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String recipeId,  String title,  double? servingsBase,  int? keepsForDays,  bool freezable,  int? freezerDays,  List<CookSession> sessions)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _RecipeCookPlan() when $default != null:
return $default(_that.recipeId,_that.title,_that.servingsBase,_that.keepsForDays,_that.freezable,_that.freezerDays,_that.sessions);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String recipeId,  String title,  double? servingsBase,  int? keepsForDays,  bool freezable,  int? freezerDays,  List<CookSession> sessions)  $default,) {final _that = this;
switch (_that) {
case _RecipeCookPlan():
return $default(_that.recipeId,_that.title,_that.servingsBase,_that.keepsForDays,_that.freezable,_that.freezerDays,_that.sessions);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String recipeId,  String title,  double? servingsBase,  int? keepsForDays,  bool freezable,  int? freezerDays,  List<CookSession> sessions)?  $default,) {final _that = this;
switch (_that) {
case _RecipeCookPlan() when $default != null:
return $default(_that.recipeId,_that.title,_that.servingsBase,_that.keepsForDays,_that.freezable,_that.freezerDays,_that.sessions);case _:
  return null;

}
}

}

/// @nodoc


class _RecipeCookPlan extends RecipeCookPlan {
  const _RecipeCookPlan({required this.recipeId, required this.title, required this.servingsBase, this.keepsForDays, this.freezable = false, this.freezerDays, final  List<CookSession> sessions = const <CookSession>[]}): _sessions = sessions,super._();
  

@override final  String recipeId;
@override final  String title;
@override final  double? servingsBase;
@override final  int? keepsForDays;
@override@JsonKey() final  bool freezable;
@override final  int? freezerDays;
 final  List<CookSession> _sessions;
@override@JsonKey() List<CookSession> get sessions {
  if (_sessions is EqualUnmodifiableListView) return _sessions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_sessions);
}


/// Create a copy of RecipeCookPlan
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$RecipeCookPlanCopyWith<_RecipeCookPlan> get copyWith => __$RecipeCookPlanCopyWithImpl<_RecipeCookPlan>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _RecipeCookPlan&&(identical(other.recipeId, recipeId) || other.recipeId == recipeId)&&(identical(other.title, title) || other.title == title)&&(identical(other.servingsBase, servingsBase) || other.servingsBase == servingsBase)&&(identical(other.keepsForDays, keepsForDays) || other.keepsForDays == keepsForDays)&&(identical(other.freezable, freezable) || other.freezable == freezable)&&(identical(other.freezerDays, freezerDays) || other.freezerDays == freezerDays)&&const DeepCollectionEquality().equals(other._sessions, _sessions));
}


@override
int get hashCode => Object.hash(runtimeType,recipeId,title,servingsBase,keepsForDays,freezable,freezerDays,const DeepCollectionEquality().hash(_sessions));

@override
String toString() {
  return 'RecipeCookPlan(recipeId: $recipeId, title: $title, servingsBase: $servingsBase, keepsForDays: $keepsForDays, freezable: $freezable, freezerDays: $freezerDays, sessions: $sessions)';
}


}

/// @nodoc
abstract mixin class _$RecipeCookPlanCopyWith<$Res> implements $RecipeCookPlanCopyWith<$Res> {
  factory _$RecipeCookPlanCopyWith(_RecipeCookPlan value, $Res Function(_RecipeCookPlan) _then) = __$RecipeCookPlanCopyWithImpl;
@override @useResult
$Res call({
 String recipeId, String title, double? servingsBase, int? keepsForDays, bool freezable, int? freezerDays, List<CookSession> sessions
});




}
/// @nodoc
class __$RecipeCookPlanCopyWithImpl<$Res>
    implements _$RecipeCookPlanCopyWith<$Res> {
  __$RecipeCookPlanCopyWithImpl(this._self, this._then);

  final _RecipeCookPlan _self;
  final $Res Function(_RecipeCookPlan) _then;

/// Create a copy of RecipeCookPlan
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? recipeId = null,Object? title = null,Object? servingsBase = freezed,Object? keepsForDays = freezed,Object? freezable = null,Object? freezerDays = freezed,Object? sessions = null,}) {
  return _then(_RecipeCookPlan(
recipeId: null == recipeId ? _self.recipeId : recipeId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,servingsBase: freezed == servingsBase ? _self.servingsBase : servingsBase // ignore: cast_nullable_to_non_nullable
as double?,keepsForDays: freezed == keepsForDays ? _self.keepsForDays : keepsForDays // ignore: cast_nullable_to_non_nullable
as int?,freezable: null == freezable ? _self.freezable : freezable // ignore: cast_nullable_to_non_nullable
as bool,freezerDays: freezed == freezerDays ? _self.freezerDays : freezerDays // ignore: cast_nullable_to_non_nullable
as int?,sessions: null == sessions ? _self._sessions : sessions // ignore: cast_nullable_to_non_nullable
as List<CookSession>,
  ));
}


}

/// @nodoc
mixin _$JarUse {

 String get recipeId; String get title; DateTime get madeOn;/// The `recipe_line_item` that names the sub-recipe.
 String get lineId;/// The other jars it takes from, when the first has not enough.
 List<DateTime> get alsoMadeOn;/// Whether the jar is past its date on the day it is used.
 bool get pastDate;/// The amount the batch takes, scaled to it; null on a numberless line.
 double? get quantity; Unit? get unit;/// The sub-recipe's own word the line was said in, when it still has it.
 RecipeMeasure? get measure;/// The same amount in batches of the sub-recipe, null when the line's
/// words cannot say it.
 double? get batches;/// The batches in the jars when a dish still to come gets to them, and
/// how many too few that is (`countJars`). Null and none for a dish
/// already cooked, and where nothing counted the jars.
 double? get left; double get short;/// The title of the sub-recipe whose line this is, null at depth one.
 String? get via;
/// Create a copy of JarUse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$JarUseCopyWith<JarUse> get copyWith => _$JarUseCopyWithImpl<JarUse>(this as JarUse, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is JarUse&&(identical(other.recipeId, recipeId) || other.recipeId == recipeId)&&(identical(other.title, title) || other.title == title)&&(identical(other.madeOn, madeOn) || other.madeOn == madeOn)&&(identical(other.lineId, lineId) || other.lineId == lineId)&&const DeepCollectionEquality().equals(other.alsoMadeOn, alsoMadeOn)&&(identical(other.pastDate, pastDate) || other.pastDate == pastDate)&&(identical(other.quantity, quantity) || other.quantity == quantity)&&(identical(other.unit, unit) || other.unit == unit)&&(identical(other.measure, measure) || other.measure == measure)&&(identical(other.batches, batches) || other.batches == batches)&&(identical(other.left, left) || other.left == left)&&(identical(other.short, short) || other.short == short)&&(identical(other.via, via) || other.via == via));
}


@override
int get hashCode => Object.hash(runtimeType,recipeId,title,madeOn,lineId,const DeepCollectionEquality().hash(alsoMadeOn),pastDate,quantity,unit,measure,batches,left,short,via);

@override
String toString() {
  return 'JarUse(recipeId: $recipeId, title: $title, madeOn: $madeOn, lineId: $lineId, alsoMadeOn: $alsoMadeOn, pastDate: $pastDate, quantity: $quantity, unit: $unit, measure: $measure, batches: $batches, left: $left, short: $short, via: $via)';
}


}

/// @nodoc
abstract mixin class $JarUseCopyWith<$Res>  {
  factory $JarUseCopyWith(JarUse value, $Res Function(JarUse) _then) = _$JarUseCopyWithImpl;
@useResult
$Res call({
 String recipeId, String title, DateTime madeOn, String lineId, List<DateTime> alsoMadeOn, bool pastDate, double? quantity, Unit? unit, RecipeMeasure? measure, double? batches, double? left, double short, String? via
});




}
/// @nodoc
class _$JarUseCopyWithImpl<$Res>
    implements $JarUseCopyWith<$Res> {
  _$JarUseCopyWithImpl(this._self, this._then);

  final JarUse _self;
  final $Res Function(JarUse) _then;

/// Create a copy of JarUse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? recipeId = null,Object? title = null,Object? madeOn = null,Object? lineId = null,Object? alsoMadeOn = null,Object? pastDate = null,Object? quantity = freezed,Object? unit = freezed,Object? measure = freezed,Object? batches = freezed,Object? left = freezed,Object? short = null,Object? via = freezed,}) {
  return _then(_self.copyWith(
recipeId: null == recipeId ? _self.recipeId : recipeId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,madeOn: null == madeOn ? _self.madeOn : madeOn // ignore: cast_nullable_to_non_nullable
as DateTime,lineId: null == lineId ? _self.lineId : lineId // ignore: cast_nullable_to_non_nullable
as String,alsoMadeOn: null == alsoMadeOn ? _self.alsoMadeOn : alsoMadeOn // ignore: cast_nullable_to_non_nullable
as List<DateTime>,pastDate: null == pastDate ? _self.pastDate : pastDate // ignore: cast_nullable_to_non_nullable
as bool,quantity: freezed == quantity ? _self.quantity : quantity // ignore: cast_nullable_to_non_nullable
as double?,unit: freezed == unit ? _self.unit : unit // ignore: cast_nullable_to_non_nullable
as Unit?,measure: freezed == measure ? _self.measure : measure // ignore: cast_nullable_to_non_nullable
as RecipeMeasure?,batches: freezed == batches ? _self.batches : batches // ignore: cast_nullable_to_non_nullable
as double?,left: freezed == left ? _self.left : left // ignore: cast_nullable_to_non_nullable
as double?,short: null == short ? _self.short : short // ignore: cast_nullable_to_non_nullable
as double,via: freezed == via ? _self.via : via // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [JarUse].
extension JarUsePatterns on JarUse {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _JarUse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _JarUse() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _JarUse value)  $default,){
final _that = this;
switch (_that) {
case _JarUse():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _JarUse value)?  $default,){
final _that = this;
switch (_that) {
case _JarUse() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String recipeId,  String title,  DateTime madeOn,  String lineId,  List<DateTime> alsoMadeOn,  bool pastDate,  double? quantity,  Unit? unit,  RecipeMeasure? measure,  double? batches,  double? left,  double short,  String? via)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _JarUse() when $default != null:
return $default(_that.recipeId,_that.title,_that.madeOn,_that.lineId,_that.alsoMadeOn,_that.pastDate,_that.quantity,_that.unit,_that.measure,_that.batches,_that.left,_that.short,_that.via);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String recipeId,  String title,  DateTime madeOn,  String lineId,  List<DateTime> alsoMadeOn,  bool pastDate,  double? quantity,  Unit? unit,  RecipeMeasure? measure,  double? batches,  double? left,  double short,  String? via)  $default,) {final _that = this;
switch (_that) {
case _JarUse():
return $default(_that.recipeId,_that.title,_that.madeOn,_that.lineId,_that.alsoMadeOn,_that.pastDate,_that.quantity,_that.unit,_that.measure,_that.batches,_that.left,_that.short,_that.via);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String recipeId,  String title,  DateTime madeOn,  String lineId,  List<DateTime> alsoMadeOn,  bool pastDate,  double? quantity,  Unit? unit,  RecipeMeasure? measure,  double? batches,  double? left,  double short,  String? via)?  $default,) {final _that = this;
switch (_that) {
case _JarUse() when $default != null:
return $default(_that.recipeId,_that.title,_that.madeOn,_that.lineId,_that.alsoMadeOn,_that.pastDate,_that.quantity,_that.unit,_that.measure,_that.batches,_that.left,_that.short,_that.via);case _:
  return null;

}
}

}

/// @nodoc


class _JarUse implements JarUse {
  const _JarUse({required this.recipeId, required this.title, required this.madeOn, required this.lineId, final  List<DateTime> alsoMadeOn = const <DateTime>[], this.pastDate = false, this.quantity, this.unit, this.measure, this.batches, this.left, this.short = 0, this.via}): _alsoMadeOn = alsoMadeOn;
  

@override final  String recipeId;
@override final  String title;
@override final  DateTime madeOn;
/// The `recipe_line_item` that names the sub-recipe.
@override final  String lineId;
/// The other jars it takes from, when the first has not enough.
 final  List<DateTime> _alsoMadeOn;
/// The other jars it takes from, when the first has not enough.
@override@JsonKey() List<DateTime> get alsoMadeOn {
  if (_alsoMadeOn is EqualUnmodifiableListView) return _alsoMadeOn;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_alsoMadeOn);
}

/// Whether the jar is past its date on the day it is used.
@override@JsonKey() final  bool pastDate;
/// The amount the batch takes, scaled to it; null on a numberless line.
@override final  double? quantity;
@override final  Unit? unit;
/// The sub-recipe's own word the line was said in, when it still has it.
@override final  RecipeMeasure? measure;
/// The same amount in batches of the sub-recipe, null when the line's
/// words cannot say it.
@override final  double? batches;
/// The batches in the jars when a dish still to come gets to them, and
/// how many too few that is (`countJars`). Null and none for a dish
/// already cooked, and where nothing counted the jars.
@override final  double? left;
@override@JsonKey() final  double short;
/// The title of the sub-recipe whose line this is, null at depth one.
@override final  String? via;

/// Create a copy of JarUse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$JarUseCopyWith<_JarUse> get copyWith => __$JarUseCopyWithImpl<_JarUse>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _JarUse&&(identical(other.recipeId, recipeId) || other.recipeId == recipeId)&&(identical(other.title, title) || other.title == title)&&(identical(other.madeOn, madeOn) || other.madeOn == madeOn)&&(identical(other.lineId, lineId) || other.lineId == lineId)&&const DeepCollectionEquality().equals(other._alsoMadeOn, _alsoMadeOn)&&(identical(other.pastDate, pastDate) || other.pastDate == pastDate)&&(identical(other.quantity, quantity) || other.quantity == quantity)&&(identical(other.unit, unit) || other.unit == unit)&&(identical(other.measure, measure) || other.measure == measure)&&(identical(other.batches, batches) || other.batches == batches)&&(identical(other.left, left) || other.left == left)&&(identical(other.short, short) || other.short == short)&&(identical(other.via, via) || other.via == via));
}


@override
int get hashCode => Object.hash(runtimeType,recipeId,title,madeOn,lineId,const DeepCollectionEquality().hash(_alsoMadeOn),pastDate,quantity,unit,measure,batches,left,short,via);

@override
String toString() {
  return 'JarUse(recipeId: $recipeId, title: $title, madeOn: $madeOn, lineId: $lineId, alsoMadeOn: $alsoMadeOn, pastDate: $pastDate, quantity: $quantity, unit: $unit, measure: $measure, batches: $batches, left: $left, short: $short, via: $via)';
}


}

/// @nodoc
abstract mixin class _$JarUseCopyWith<$Res> implements $JarUseCopyWith<$Res> {
  factory _$JarUseCopyWith(_JarUse value, $Res Function(_JarUse) _then) = __$JarUseCopyWithImpl;
@override @useResult
$Res call({
 String recipeId, String title, DateTime madeOn, String lineId, List<DateTime> alsoMadeOn, bool pastDate, double? quantity, Unit? unit, RecipeMeasure? measure, double? batches, double? left, double short, String? via
});




}
/// @nodoc
class __$JarUseCopyWithImpl<$Res>
    implements _$JarUseCopyWith<$Res> {
  __$JarUseCopyWithImpl(this._self, this._then);

  final _JarUse _self;
  final $Res Function(_JarUse) _then;

/// Create a copy of JarUse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? recipeId = null,Object? title = null,Object? madeOn = null,Object? lineId = null,Object? alsoMadeOn = null,Object? pastDate = null,Object? quantity = freezed,Object? unit = freezed,Object? measure = freezed,Object? batches = freezed,Object? left = freezed,Object? short = null,Object? via = freezed,}) {
  return _then(_JarUse(
recipeId: null == recipeId ? _self.recipeId : recipeId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,madeOn: null == madeOn ? _self.madeOn : madeOn // ignore: cast_nullable_to_non_nullable
as DateTime,lineId: null == lineId ? _self.lineId : lineId // ignore: cast_nullable_to_non_nullable
as String,alsoMadeOn: null == alsoMadeOn ? _self._alsoMadeOn : alsoMadeOn // ignore: cast_nullable_to_non_nullable
as List<DateTime>,pastDate: null == pastDate ? _self.pastDate : pastDate // ignore: cast_nullable_to_non_nullable
as bool,quantity: freezed == quantity ? _self.quantity : quantity // ignore: cast_nullable_to_non_nullable
as double?,unit: freezed == unit ? _self.unit : unit // ignore: cast_nullable_to_non_nullable
as Unit?,measure: freezed == measure ? _self.measure : measure // ignore: cast_nullable_to_non_nullable
as RecipeMeasure?,batches: freezed == batches ? _self.batches : batches // ignore: cast_nullable_to_non_nullable
as double?,left: freezed == left ? _self.left : left // ignore: cast_nullable_to_non_nullable
as double?,short: null == short ? _self.short : short // ignore: cast_nullable_to_non_nullable
as double,via: freezed == via ? _self.via : via // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc
mixin _$ComponentDemandSource {

 String get recipeId; String get title; int get cookDay;/// The `recipe_line_item` that names the target.
 String get lineId;/// The intermediate recipe holding [lineId], and its title. Both null at
/// depth one, where the planned recipe holds it.
 String? get viaRecipeId; String? get via;/// The demanding line's catalog unit, null when it was said in one of the
/// target's own words ([measureLabel]).
 Unit? get unit; double? get quantity;/// The target's own word the demanding line was said in, when the target
/// still has it. Null when the line named no word or the word has gone.
 String? get measureLabel;/// Whether the line named a word at all; tells a missing word apart from a
/// catalog unit when [measureLabel] is null.
 bool get saysAMeasure;
/// Create a copy of ComponentDemandSource
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ComponentDemandSourceCopyWith<ComponentDemandSource> get copyWith => _$ComponentDemandSourceCopyWithImpl<ComponentDemandSource>(this as ComponentDemandSource, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ComponentDemandSource&&(identical(other.recipeId, recipeId) || other.recipeId == recipeId)&&(identical(other.title, title) || other.title == title)&&(identical(other.cookDay, cookDay) || other.cookDay == cookDay)&&(identical(other.lineId, lineId) || other.lineId == lineId)&&(identical(other.viaRecipeId, viaRecipeId) || other.viaRecipeId == viaRecipeId)&&(identical(other.via, via) || other.via == via)&&(identical(other.unit, unit) || other.unit == unit)&&(identical(other.quantity, quantity) || other.quantity == quantity)&&(identical(other.measureLabel, measureLabel) || other.measureLabel == measureLabel)&&(identical(other.saysAMeasure, saysAMeasure) || other.saysAMeasure == saysAMeasure));
}


@override
int get hashCode => Object.hash(runtimeType,recipeId,title,cookDay,lineId,viaRecipeId,via,unit,quantity,measureLabel,saysAMeasure);

@override
String toString() {
  return 'ComponentDemandSource(recipeId: $recipeId, title: $title, cookDay: $cookDay, lineId: $lineId, viaRecipeId: $viaRecipeId, via: $via, unit: $unit, quantity: $quantity, measureLabel: $measureLabel, saysAMeasure: $saysAMeasure)';
}


}

/// @nodoc
abstract mixin class $ComponentDemandSourceCopyWith<$Res>  {
  factory $ComponentDemandSourceCopyWith(ComponentDemandSource value, $Res Function(ComponentDemandSource) _then) = _$ComponentDemandSourceCopyWithImpl;
@useResult
$Res call({
 String recipeId, String title, int cookDay, String lineId, String? viaRecipeId, String? via, Unit? unit, double? quantity, String? measureLabel, bool saysAMeasure
});




}
/// @nodoc
class _$ComponentDemandSourceCopyWithImpl<$Res>
    implements $ComponentDemandSourceCopyWith<$Res> {
  _$ComponentDemandSourceCopyWithImpl(this._self, this._then);

  final ComponentDemandSource _self;
  final $Res Function(ComponentDemandSource) _then;

/// Create a copy of ComponentDemandSource
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? recipeId = null,Object? title = null,Object? cookDay = null,Object? lineId = null,Object? viaRecipeId = freezed,Object? via = freezed,Object? unit = freezed,Object? quantity = freezed,Object? measureLabel = freezed,Object? saysAMeasure = null,}) {
  return _then(_self.copyWith(
recipeId: null == recipeId ? _self.recipeId : recipeId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,cookDay: null == cookDay ? _self.cookDay : cookDay // ignore: cast_nullable_to_non_nullable
as int,lineId: null == lineId ? _self.lineId : lineId // ignore: cast_nullable_to_non_nullable
as String,viaRecipeId: freezed == viaRecipeId ? _self.viaRecipeId : viaRecipeId // ignore: cast_nullable_to_non_nullable
as String?,via: freezed == via ? _self.via : via // ignore: cast_nullable_to_non_nullable
as String?,unit: freezed == unit ? _self.unit : unit // ignore: cast_nullable_to_non_nullable
as Unit?,quantity: freezed == quantity ? _self.quantity : quantity // ignore: cast_nullable_to_non_nullable
as double?,measureLabel: freezed == measureLabel ? _self.measureLabel : measureLabel // ignore: cast_nullable_to_non_nullable
as String?,saysAMeasure: null == saysAMeasure ? _self.saysAMeasure : saysAMeasure // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [ComponentDemandSource].
extension ComponentDemandSourcePatterns on ComponentDemandSource {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ComponentDemandSource value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ComponentDemandSource() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ComponentDemandSource value)  $default,){
final _that = this;
switch (_that) {
case _ComponentDemandSource():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ComponentDemandSource value)?  $default,){
final _that = this;
switch (_that) {
case _ComponentDemandSource() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String recipeId,  String title,  int cookDay,  String lineId,  String? viaRecipeId,  String? via,  Unit? unit,  double? quantity,  String? measureLabel,  bool saysAMeasure)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ComponentDemandSource() when $default != null:
return $default(_that.recipeId,_that.title,_that.cookDay,_that.lineId,_that.viaRecipeId,_that.via,_that.unit,_that.quantity,_that.measureLabel,_that.saysAMeasure);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String recipeId,  String title,  int cookDay,  String lineId,  String? viaRecipeId,  String? via,  Unit? unit,  double? quantity,  String? measureLabel,  bool saysAMeasure)  $default,) {final _that = this;
switch (_that) {
case _ComponentDemandSource():
return $default(_that.recipeId,_that.title,_that.cookDay,_that.lineId,_that.viaRecipeId,_that.via,_that.unit,_that.quantity,_that.measureLabel,_that.saysAMeasure);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String recipeId,  String title,  int cookDay,  String lineId,  String? viaRecipeId,  String? via,  Unit? unit,  double? quantity,  String? measureLabel,  bool saysAMeasure)?  $default,) {final _that = this;
switch (_that) {
case _ComponentDemandSource() when $default != null:
return $default(_that.recipeId,_that.title,_that.cookDay,_that.lineId,_that.viaRecipeId,_that.via,_that.unit,_that.quantity,_that.measureLabel,_that.saysAMeasure);case _:
  return null;

}
}

}

/// @nodoc


class _ComponentDemandSource extends ComponentDemandSource {
  const _ComponentDemandSource({required this.recipeId, required this.title, required this.cookDay, required this.lineId, this.viaRecipeId, this.via, this.unit, this.quantity, this.measureLabel, this.saysAMeasure = false}): super._();
  

@override final  String recipeId;
@override final  String title;
@override final  int cookDay;
/// The `recipe_line_item` that names the target.
@override final  String lineId;
/// The intermediate recipe holding [lineId], and its title. Both null at
/// depth one, where the planned recipe holds it.
@override final  String? viaRecipeId;
@override final  String? via;
/// The demanding line's catalog unit, null when it was said in one of the
/// target's own words ([measureLabel]).
@override final  Unit? unit;
@override final  double? quantity;
/// The target's own word the demanding line was said in, when the target
/// still has it. Null when the line named no word or the word has gone.
@override final  String? measureLabel;
/// Whether the line named a word at all; tells a missing word apart from a
/// catalog unit when [measureLabel] is null.
@override@JsonKey() final  bool saysAMeasure;

/// Create a copy of ComponentDemandSource
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ComponentDemandSourceCopyWith<_ComponentDemandSource> get copyWith => __$ComponentDemandSourceCopyWithImpl<_ComponentDemandSource>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _ComponentDemandSource&&(identical(other.recipeId, recipeId) || other.recipeId == recipeId)&&(identical(other.title, title) || other.title == title)&&(identical(other.cookDay, cookDay) || other.cookDay == cookDay)&&(identical(other.lineId, lineId) || other.lineId == lineId)&&(identical(other.viaRecipeId, viaRecipeId) || other.viaRecipeId == viaRecipeId)&&(identical(other.via, via) || other.via == via)&&(identical(other.unit, unit) || other.unit == unit)&&(identical(other.quantity, quantity) || other.quantity == quantity)&&(identical(other.measureLabel, measureLabel) || other.measureLabel == measureLabel)&&(identical(other.saysAMeasure, saysAMeasure) || other.saysAMeasure == saysAMeasure));
}


@override
int get hashCode => Object.hash(runtimeType,recipeId,title,cookDay,lineId,viaRecipeId,via,unit,quantity,measureLabel,saysAMeasure);

@override
String toString() {
  return 'ComponentDemandSource(recipeId: $recipeId, title: $title, cookDay: $cookDay, lineId: $lineId, viaRecipeId: $viaRecipeId, via: $via, unit: $unit, quantity: $quantity, measureLabel: $measureLabel, saysAMeasure: $saysAMeasure)';
}


}

/// @nodoc
abstract mixin class _$ComponentDemandSourceCopyWith<$Res> implements $ComponentDemandSourceCopyWith<$Res> {
  factory _$ComponentDemandSourceCopyWith(_ComponentDemandSource value, $Res Function(_ComponentDemandSource) _then) = __$ComponentDemandSourceCopyWithImpl;
@override @useResult
$Res call({
 String recipeId, String title, int cookDay, String lineId, String? viaRecipeId, String? via, Unit? unit, double? quantity, String? measureLabel, bool saysAMeasure
});




}
/// @nodoc
class __$ComponentDemandSourceCopyWithImpl<$Res>
    implements _$ComponentDemandSourceCopyWith<$Res> {
  __$ComponentDemandSourceCopyWithImpl(this._self, this._then);

  final _ComponentDemandSource _self;
  final $Res Function(_ComponentDemandSource) _then;

/// Create a copy of ComponentDemandSource
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? recipeId = null,Object? title = null,Object? cookDay = null,Object? lineId = null,Object? viaRecipeId = freezed,Object? via = freezed,Object? unit = freezed,Object? quantity = freezed,Object? measureLabel = freezed,Object? saysAMeasure = null,}) {
  return _then(_ComponentDemandSource(
recipeId: null == recipeId ? _self.recipeId : recipeId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,cookDay: null == cookDay ? _self.cookDay : cookDay // ignore: cast_nullable_to_non_nullable
as int,lineId: null == lineId ? _self.lineId : lineId // ignore: cast_nullable_to_non_nullable
as String,viaRecipeId: freezed == viaRecipeId ? _self.viaRecipeId : viaRecipeId // ignore: cast_nullable_to_non_nullable
as String?,via: freezed == via ? _self.via : via // ignore: cast_nullable_to_non_nullable
as String?,unit: freezed == unit ? _self.unit : unit // ignore: cast_nullable_to_non_nullable
as Unit?,quantity: freezed == quantity ? _self.quantity : quantity // ignore: cast_nullable_to_non_nullable
as double?,measureLabel: freezed == measureLabel ? _self.measureLabel : measureLabel // ignore: cast_nullable_to_non_nullable
as String?,saysAMeasure: null == saysAMeasure ? _self.saysAMeasure : saysAMeasure // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc
mixin _$ComponentGap {

/// The sub-recipe that cannot be derived.
 String get recipeId; String get title; UnresolvedComponentAmount get reason; List<ComponentDemandSource> get demandedBy;
/// Create a copy of ComponentGap
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ComponentGapCopyWith<ComponentGap> get copyWith => _$ComponentGapCopyWithImpl<ComponentGap>(this as ComponentGap, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ComponentGap&&(identical(other.recipeId, recipeId) || other.recipeId == recipeId)&&(identical(other.title, title) || other.title == title)&&(identical(other.reason, reason) || other.reason == reason)&&const DeepCollectionEquality().equals(other.demandedBy, demandedBy));
}


@override
int get hashCode => Object.hash(runtimeType,recipeId,title,reason,const DeepCollectionEquality().hash(demandedBy));

@override
String toString() {
  return 'ComponentGap(recipeId: $recipeId, title: $title, reason: $reason, demandedBy: $demandedBy)';
}


}

/// @nodoc
abstract mixin class $ComponentGapCopyWith<$Res>  {
  factory $ComponentGapCopyWith(ComponentGap value, $Res Function(ComponentGap) _then) = _$ComponentGapCopyWithImpl;
@useResult
$Res call({
 String recipeId, String title, UnresolvedComponentAmount reason, List<ComponentDemandSource> demandedBy
});




}
/// @nodoc
class _$ComponentGapCopyWithImpl<$Res>
    implements $ComponentGapCopyWith<$Res> {
  _$ComponentGapCopyWithImpl(this._self, this._then);

  final ComponentGap _self;
  final $Res Function(ComponentGap) _then;

/// Create a copy of ComponentGap
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? recipeId = null,Object? title = null,Object? reason = null,Object? demandedBy = null,}) {
  return _then(_self.copyWith(
recipeId: null == recipeId ? _self.recipeId : recipeId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as UnresolvedComponentAmount,demandedBy: null == demandedBy ? _self.demandedBy : demandedBy // ignore: cast_nullable_to_non_nullable
as List<ComponentDemandSource>,
  ));
}

}


/// Adds pattern-matching-related methods to [ComponentGap].
extension ComponentGapPatterns on ComponentGap {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ComponentGap value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ComponentGap() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ComponentGap value)  $default,){
final _that = this;
switch (_that) {
case _ComponentGap():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ComponentGap value)?  $default,){
final _that = this;
switch (_that) {
case _ComponentGap() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String recipeId,  String title,  UnresolvedComponentAmount reason,  List<ComponentDemandSource> demandedBy)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ComponentGap() when $default != null:
return $default(_that.recipeId,_that.title,_that.reason,_that.demandedBy);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String recipeId,  String title,  UnresolvedComponentAmount reason,  List<ComponentDemandSource> demandedBy)  $default,) {final _that = this;
switch (_that) {
case _ComponentGap():
return $default(_that.recipeId,_that.title,_that.reason,_that.demandedBy);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String recipeId,  String title,  UnresolvedComponentAmount reason,  List<ComponentDemandSource> demandedBy)?  $default,) {final _that = this;
switch (_that) {
case _ComponentGap() when $default != null:
return $default(_that.recipeId,_that.title,_that.reason,_that.demandedBy);case _:
  return null;

}
}

}

/// @nodoc


class _ComponentGap implements ComponentGap {
  const _ComponentGap({required this.recipeId, required this.title, required this.reason, final  List<ComponentDemandSource> demandedBy = const <ComponentDemandSource>[]}): _demandedBy = demandedBy;
  

/// The sub-recipe that cannot be derived.
@override final  String recipeId;
@override final  String title;
@override final  UnresolvedComponentAmount reason;
 final  List<ComponentDemandSource> _demandedBy;
@override@JsonKey() List<ComponentDemandSource> get demandedBy {
  if (_demandedBy is EqualUnmodifiableListView) return _demandedBy;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_demandedBy);
}


/// Create a copy of ComponentGap
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ComponentGapCopyWith<_ComponentGap> get copyWith => __$ComponentGapCopyWithImpl<_ComponentGap>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _ComponentGap&&(identical(other.recipeId, recipeId) || other.recipeId == recipeId)&&(identical(other.title, title) || other.title == title)&&(identical(other.reason, reason) || other.reason == reason)&&const DeepCollectionEquality().equals(other._demandedBy, _demandedBy));
}


@override
int get hashCode => Object.hash(runtimeType,recipeId,title,reason,const DeepCollectionEquality().hash(_demandedBy));

@override
String toString() {
  return 'ComponentGap(recipeId: $recipeId, title: $title, reason: $reason, demandedBy: $demandedBy)';
}


}

/// @nodoc
abstract mixin class _$ComponentGapCopyWith<$Res> implements $ComponentGapCopyWith<$Res> {
  factory _$ComponentGapCopyWith(_ComponentGap value, $Res Function(_ComponentGap) _then) = __$ComponentGapCopyWithImpl;
@override @useResult
$Res call({
 String recipeId, String title, UnresolvedComponentAmount reason, List<ComponentDemandSource> demandedBy
});




}
/// @nodoc
class __$ComponentGapCopyWithImpl<$Res>
    implements _$ComponentGapCopyWith<$Res> {
  __$ComponentGapCopyWithImpl(this._self, this._then);

  final _ComponentGap _self;
  final $Res Function(_ComponentGap) _then;

/// Create a copy of ComponentGap
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? recipeId = null,Object? title = null,Object? reason = null,Object? demandedBy = null,}) {
  return _then(_ComponentGap(
recipeId: null == recipeId ? _self.recipeId : recipeId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as UnresolvedComponentAmount,demandedBy: null == demandedBy ? _self._demandedBy : demandedBy // ignore: cast_nullable_to_non_nullable
as List<ComponentDemandSource>,
  ));
}


}

/// @nodoc
mixin _$MealGap {

 String get recipeId; String get title;/// The week's own meals of it, ascending by day.
 List<CoveredMeal> get meals;
/// Create a copy of MealGap
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$MealGapCopyWith<MealGap> get copyWith => _$MealGapCopyWithImpl<MealGap>(this as MealGap, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is MealGap&&(identical(other.recipeId, recipeId) || other.recipeId == recipeId)&&(identical(other.title, title) || other.title == title)&&const DeepCollectionEquality().equals(other.meals, meals));
}


@override
int get hashCode => Object.hash(runtimeType,recipeId,title,const DeepCollectionEquality().hash(meals));

@override
String toString() {
  return 'MealGap(recipeId: $recipeId, title: $title, meals: $meals)';
}


}

/// @nodoc
abstract mixin class $MealGapCopyWith<$Res>  {
  factory $MealGapCopyWith(MealGap value, $Res Function(MealGap) _then) = _$MealGapCopyWithImpl;
@useResult
$Res call({
 String recipeId, String title, List<CoveredMeal> meals
});




}
/// @nodoc
class _$MealGapCopyWithImpl<$Res>
    implements $MealGapCopyWith<$Res> {
  _$MealGapCopyWithImpl(this._self, this._then);

  final MealGap _self;
  final $Res Function(MealGap) _then;

/// Create a copy of MealGap
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? recipeId = null,Object? title = null,Object? meals = null,}) {
  return _then(_self.copyWith(
recipeId: null == recipeId ? _self.recipeId : recipeId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,meals: null == meals ? _self.meals : meals // ignore: cast_nullable_to_non_nullable
as List<CoveredMeal>,
  ));
}

}


/// Adds pattern-matching-related methods to [MealGap].
extension MealGapPatterns on MealGap {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _MealGap value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _MealGap() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _MealGap value)  $default,){
final _that = this;
switch (_that) {
case _MealGap():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _MealGap value)?  $default,){
final _that = this;
switch (_that) {
case _MealGap() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String recipeId,  String title,  List<CoveredMeal> meals)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _MealGap() when $default != null:
return $default(_that.recipeId,_that.title,_that.meals);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String recipeId,  String title,  List<CoveredMeal> meals)  $default,) {final _that = this;
switch (_that) {
case _MealGap():
return $default(_that.recipeId,_that.title,_that.meals);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String recipeId,  String title,  List<CoveredMeal> meals)?  $default,) {final _that = this;
switch (_that) {
case _MealGap() when $default != null:
return $default(_that.recipeId,_that.title,_that.meals);case _:
  return null;

}
}

}

/// @nodoc


class _MealGap extends MealGap {
  const _MealGap({required this.recipeId, required this.title, final  List<CoveredMeal> meals = const <CoveredMeal>[]}): _meals = meals,super._();
  

@override final  String recipeId;
@override final  String title;
/// The week's own meals of it, ascending by day.
 final  List<CoveredMeal> _meals;
/// The week's own meals of it, ascending by day.
@override@JsonKey() List<CoveredMeal> get meals {
  if (_meals is EqualUnmodifiableListView) return _meals;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_meals);
}


/// Create a copy of MealGap
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$MealGapCopyWith<_MealGap> get copyWith => __$MealGapCopyWithImpl<_MealGap>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _MealGap&&(identical(other.recipeId, recipeId) || other.recipeId == recipeId)&&(identical(other.title, title) || other.title == title)&&const DeepCollectionEquality().equals(other._meals, _meals));
}


@override
int get hashCode => Object.hash(runtimeType,recipeId,title,const DeepCollectionEquality().hash(_meals));

@override
String toString() {
  return 'MealGap(recipeId: $recipeId, title: $title, meals: $meals)';
}


}

/// @nodoc
abstract mixin class _$MealGapCopyWith<$Res> implements $MealGapCopyWith<$Res> {
  factory _$MealGapCopyWith(_MealGap value, $Res Function(_MealGap) _then) = __$MealGapCopyWithImpl;
@override @useResult
$Res call({
 String recipeId, String title, List<CoveredMeal> meals
});




}
/// @nodoc
class __$MealGapCopyWithImpl<$Res>
    implements _$MealGapCopyWith<$Res> {
  __$MealGapCopyWithImpl(this._self, this._then);

  final _MealGap _self;
  final $Res Function(_MealGap) _then;

/// Create a copy of MealGap
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? recipeId = null,Object? title = null,Object? meals = null,}) {
  return _then(_MealGap(
recipeId: null == recipeId ? _self.recipeId : recipeId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,meals: null == meals ? _self._meals : meals // ignore: cast_nullable_to_non_nullable
as List<CoveredMeal>,
  ));
}


}

/// @nodoc
mixin _$CookPlan {

 List<RecipeCookPlan> get recipes; List<ComponentGap> get gaps;/// The planned recipes with no servings to scale by, by first day.
 List<MealGap> get mealGaps;/// This week's meals of a cooking bought in an earlier week, by entry id,
/// each with that cooking's session counted from this week's first day
/// (so its cook day is below 0). Not cooked, bought or costed here.
 Map<String, CookSession> get eatenFromEarlier;
/// Create a copy of CookPlan
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CookPlanCopyWith<CookPlan> get copyWith => _$CookPlanCopyWithImpl<CookPlan>(this as CookPlan, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CookPlan&&const DeepCollectionEquality().equals(other.recipes, recipes)&&const DeepCollectionEquality().equals(other.gaps, gaps)&&const DeepCollectionEquality().equals(other.mealGaps, mealGaps)&&const DeepCollectionEquality().equals(other.eatenFromEarlier, eatenFromEarlier));
}


@override
int get hashCode => Object.hash(runtimeType,const DeepCollectionEquality().hash(recipes),const DeepCollectionEquality().hash(gaps),const DeepCollectionEquality().hash(mealGaps),const DeepCollectionEquality().hash(eatenFromEarlier));

@override
String toString() {
  return 'CookPlan(recipes: $recipes, gaps: $gaps, mealGaps: $mealGaps, eatenFromEarlier: $eatenFromEarlier)';
}


}

/// @nodoc
abstract mixin class $CookPlanCopyWith<$Res>  {
  factory $CookPlanCopyWith(CookPlan value, $Res Function(CookPlan) _then) = _$CookPlanCopyWithImpl;
@useResult
$Res call({
 List<RecipeCookPlan> recipes, List<ComponentGap> gaps, List<MealGap> mealGaps, Map<String, CookSession> eatenFromEarlier
});




}
/// @nodoc
class _$CookPlanCopyWithImpl<$Res>
    implements $CookPlanCopyWith<$Res> {
  _$CookPlanCopyWithImpl(this._self, this._then);

  final CookPlan _self;
  final $Res Function(CookPlan) _then;

/// Create a copy of CookPlan
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? recipes = null,Object? gaps = null,Object? mealGaps = null,Object? eatenFromEarlier = null,}) {
  return _then(_self.copyWith(
recipes: null == recipes ? _self.recipes : recipes // ignore: cast_nullable_to_non_nullable
as List<RecipeCookPlan>,gaps: null == gaps ? _self.gaps : gaps // ignore: cast_nullable_to_non_nullable
as List<ComponentGap>,mealGaps: null == mealGaps ? _self.mealGaps : mealGaps // ignore: cast_nullable_to_non_nullable
as List<MealGap>,eatenFromEarlier: null == eatenFromEarlier ? _self.eatenFromEarlier : eatenFromEarlier // ignore: cast_nullable_to_non_nullable
as Map<String, CookSession>,
  ));
}

}


/// Adds pattern-matching-related methods to [CookPlan].
extension CookPlanPatterns on CookPlan {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CookPlan value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CookPlan() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CookPlan value)  $default,){
final _that = this;
switch (_that) {
case _CookPlan():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CookPlan value)?  $default,){
final _that = this;
switch (_that) {
case _CookPlan() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( List<RecipeCookPlan> recipes,  List<ComponentGap> gaps,  List<MealGap> mealGaps,  Map<String, CookSession> eatenFromEarlier)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CookPlan() when $default != null:
return $default(_that.recipes,_that.gaps,_that.mealGaps,_that.eatenFromEarlier);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( List<RecipeCookPlan> recipes,  List<ComponentGap> gaps,  List<MealGap> mealGaps,  Map<String, CookSession> eatenFromEarlier)  $default,) {final _that = this;
switch (_that) {
case _CookPlan():
return $default(_that.recipes,_that.gaps,_that.mealGaps,_that.eatenFromEarlier);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( List<RecipeCookPlan> recipes,  List<ComponentGap> gaps,  List<MealGap> mealGaps,  Map<String, CookSession> eatenFromEarlier)?  $default,) {final _that = this;
switch (_that) {
case _CookPlan() when $default != null:
return $default(_that.recipes,_that.gaps,_that.mealGaps,_that.eatenFromEarlier);case _:
  return null;

}
}

}

/// @nodoc


class _CookPlan extends CookPlan {
  const _CookPlan({final  List<RecipeCookPlan> recipes = const <RecipeCookPlan>[], final  List<ComponentGap> gaps = const <ComponentGap>[], final  List<MealGap> mealGaps = const <MealGap>[], final  Map<String, CookSession> eatenFromEarlier = const <String, CookSession>{}}): _recipes = recipes,_gaps = gaps,_mealGaps = mealGaps,_eatenFromEarlier = eatenFromEarlier,super._();
  

 final  List<RecipeCookPlan> _recipes;
@override@JsonKey() List<RecipeCookPlan> get recipes {
  if (_recipes is EqualUnmodifiableListView) return _recipes;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_recipes);
}

 final  List<ComponentGap> _gaps;
@override@JsonKey() List<ComponentGap> get gaps {
  if (_gaps is EqualUnmodifiableListView) return _gaps;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_gaps);
}

/// The planned recipes with no servings to scale by, by first day.
 final  List<MealGap> _mealGaps;
/// The planned recipes with no servings to scale by, by first day.
@override@JsonKey() List<MealGap> get mealGaps {
  if (_mealGaps is EqualUnmodifiableListView) return _mealGaps;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_mealGaps);
}

/// This week's meals of a cooking bought in an earlier week, by entry id,
/// each with that cooking's session counted from this week's first day
/// (so its cook day is below 0). Not cooked, bought or costed here.
 final  Map<String, CookSession> _eatenFromEarlier;
/// This week's meals of a cooking bought in an earlier week, by entry id,
/// each with that cooking's session counted from this week's first day
/// (so its cook day is below 0). Not cooked, bought or costed here.
@override@JsonKey() Map<String, CookSession> get eatenFromEarlier {
  if (_eatenFromEarlier is EqualUnmodifiableMapView) return _eatenFromEarlier;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_eatenFromEarlier);
}


/// Create a copy of CookPlan
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CookPlanCopyWith<_CookPlan> get copyWith => __$CookPlanCopyWithImpl<_CookPlan>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _CookPlan&&const DeepCollectionEquality().equals(other._recipes, _recipes)&&const DeepCollectionEquality().equals(other._gaps, _gaps)&&const DeepCollectionEquality().equals(other._mealGaps, _mealGaps)&&const DeepCollectionEquality().equals(other._eatenFromEarlier, _eatenFromEarlier));
}


@override
int get hashCode => Object.hash(runtimeType,const DeepCollectionEquality().hash(_recipes),const DeepCollectionEquality().hash(_gaps),const DeepCollectionEquality().hash(_mealGaps),const DeepCollectionEquality().hash(_eatenFromEarlier));

@override
String toString() {
  return 'CookPlan(recipes: $recipes, gaps: $gaps, mealGaps: $mealGaps, eatenFromEarlier: $eatenFromEarlier)';
}


}

/// @nodoc
abstract mixin class _$CookPlanCopyWith<$Res> implements $CookPlanCopyWith<$Res> {
  factory _$CookPlanCopyWith(_CookPlan value, $Res Function(_CookPlan) _then) = __$CookPlanCopyWithImpl;
@override @useResult
$Res call({
 List<RecipeCookPlan> recipes, List<ComponentGap> gaps, List<MealGap> mealGaps, Map<String, CookSession> eatenFromEarlier
});




}
/// @nodoc
class __$CookPlanCopyWithImpl<$Res>
    implements _$CookPlanCopyWith<$Res> {
  __$CookPlanCopyWithImpl(this._self, this._then);

  final _CookPlan _self;
  final $Res Function(_CookPlan) _then;

/// Create a copy of CookPlan
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? recipes = null,Object? gaps = null,Object? mealGaps = null,Object? eatenFromEarlier = null,}) {
  return _then(_CookPlan(
recipes: null == recipes ? _self._recipes : recipes // ignore: cast_nullable_to_non_nullable
as List<RecipeCookPlan>,gaps: null == gaps ? _self._gaps : gaps // ignore: cast_nullable_to_non_nullable
as List<ComponentGap>,mealGaps: null == mealGaps ? _self._mealGaps : mealGaps // ignore: cast_nullable_to_non_nullable
as List<MealGap>,eatenFromEarlier: null == eatenFromEarlier ? _self._eatenFromEarlier : eatenFromEarlier // ignore: cast_nullable_to_non_nullable
as Map<String, CookSession>,
  ));
}


}

// dart format on

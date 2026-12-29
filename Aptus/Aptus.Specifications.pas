unit Aptus.Specifications;

interface

uses
  Aptus.Core;

type
  /// <summary>Defines a reusable rule for testing values and combining the result with other rules.</summary>
  ISpecification<T> = interface
    ['{E516E6C7-2E3A-4F16-94DE-F041C3E125B9}']

    /// <summary>Returns True if the candidate satisfies this specification.</summary>
    /// <param name="Candidate">The value to test.</param>
    function IsSatisfiedBy(const Candidate: T): Boolean;

    /// <summary>Returns a predicate that tests values against this specification.</summary>
    /// <remarks>The predicate keeps the specification alive for as long as it is in use.</remarks>
    function ToPredicate: TConstPredicate<T>;

    /// <summary>Returns a new specification that requires both this rule and the supplied rule to pass.</summary>
    /// <param name="aOther">The rule to test only if this specification accepts the candidate.</param>
    /// <exception cref="EEnsureError">The supplied specification is nil.</exception>
    function AndAlso(const aOther: ISpecification<T>): ISpecification<T>;

    /// <summary>Returns a new specification that accepts a value when either rule passes.</summary>
    /// <param name="aOther">The rule to test only if this specification rejects the candidate.</param>
    /// <exception cref="EEnsureError">The supplied specification is nil.</exception>
    function OrElse(const aOther: ISpecification<T>): ISpecification<T>;

    /// <summary>Returns a new specification that accepts exactly the values this one rejects.</summary>
    function NotThis: ISpecification<T>;
  end;

  /// <summary>Exposes the left and right rules of a specification that requires both to pass.</summary>
  IAndSpecification<T> = interface(ISpecification<T>)
    ['{9F734B3F-1F3C-4A1B-9D91-6A2D2F2A2B6B}']

    /// <summary>Returns the rule evaluated first.</summary>
    function Left: ISpecification<T>;

    /// <summary>Returns the rule evaluated only when the left rule succeeds.</summary>
    function Right: ISpecification<T>;
  end;

  /// <summary>Exposes the left and right rules of a specification that requires either to pass.</summary>
  IOrSpecification<T> = interface(ISpecification<T>)
    ['{4E1A1C6F-1C06-4DF0-9C0D-7E56E0BE9F7B}']

    /// <summary>Returns the rule evaluated first.</summary>
    function Left: ISpecification<T>;

    /// <summary>Returns the rule evaluated only when the left rule fails.</summary>
    function Right: ISpecification<T>;
  end;

  /// <summary>Exposes the rule whose result is reversed by this specification.</summary>
  INotSpecification<T> = interface(ISpecification<T>)
    ['{B5B1D1F0-8E88-4E76-A0AA-7A6A9A1B3C2C}']

    /// <summary>Returns the original rule whose result this specification reverses.</summary>
    function Inner: ISpecification<T>;
  end;

  /// <summary>Provides a base class for defining a rule and combining it with other specifications.</summary>
  TSpecification<T> = class(TInterfacedObject, ISpecification<T>)
  public
    /// <summary>Returns True if the candidate satisfies this specification.</summary>
    /// <param name="aCandidate">The value to test.</param>
    function IsSatisfiedBy(const aCandidate: T): Boolean; virtual; abstract;

    /// <summary>Returns a predicate that tests values against this specification.</summary>
    /// <remarks>The predicate keeps the specification alive for as long as it is in use.</remarks>
    function ToPredicate: TConstPredicate<T>;

    /// <summary>Returns a new specification that requires both this rule and the supplied rule to pass.</summary>
    /// <param name="aOther">The rule to test only if this specification accepts the candidate.</param>
    /// <exception cref="EEnsureError">The supplied specification is nil.</exception>
    function AndAlso(const aOther: ISpecification<T>): ISpecification<T>;

    /// <summary>Returns a new specification that accepts a value when either rule passes.</summary>
    /// <param name="aOther">The rule to test only if this specification rejects the candidate.</param>
    /// <exception cref="EEnsureError">The supplied specification is nil.</exception>
    function OrElse(const aOther: ISpecification<T>): ISpecification<T>;

    /// <summary>Returns a new specification that accepts exactly the values this one rejects.</summary>
    function NotThis: ISpecification<T>;

    /// <summary>Creates a specification that accepts a value when the supplied predicate returns True.</summary>
    /// <param name="aPredicate">A function that returns True for values to accept.</param>
    /// <exception cref="EEnsureError">The predicate is nil.</exception>
    class function FromPredicate(const aPredicate: TConstPredicate<T>): ISpecification<T>; static;
  end;

  /// <summary>Accepts a candidate only when it satisfies both rules, testing the left rule first.</summary>
  TAndSpecification<T> = class(TSpecification<T>, IAndSpecification<T>)
  private
    fLeft, fRight: ISpecification<T>;
  public
    /// <summary>Combines two rules so that both must pass.</summary>
    /// <param name="aLeft">The first rule to test.</param>
    /// <param name="aRight">The rule to test only if the first rule passes.</param>
    /// <exception cref="EEnsureError">Either specification is nil.</exception>
    constructor Create(const aLeft, aRight: ISpecification<T>);

    /// <summary>Returns True if both rules pass. Skips the right rule when the left rule fails.</summary>
    /// <param name="aCandidate">The value to test.</param>
    function IsSatisfiedBy(const aCandidate: T): Boolean; override;

    /// <summary>Returns the rule evaluated first.</summary>
    function Left: ISpecification<T>;

    /// <summary>Returns the rule evaluated only when the left rule succeeds.</summary>
    function Right: ISpecification<T>;
  end;

  /// <summary>Accepts a candidate as soon as either rule succeeds, testing the left rule first.</summary>
  TOrSpecification<T> = class(TSpecification<T>, IOrSpecification<T>)
  private
    fLeft, fRight: ISpecification<T>;
  public
    /// <summary>Combines two rules so that at least one must pass.</summary>
    /// <param name="aLeft">The first rule to test.</param>
    /// <param name="aRight">The rule to test only if the first rule fails.</param>
    /// <exception cref="EEnsureError">Either specification is nil.</exception>
    constructor Create(const aLeft, aRight: ISpecification<T>);

    /// <summary>Returns True if either rule passes. Skips the right rule when the left rule succeeds.</summary>
    /// <param name="aCandidate">The value to test.</param>
    function IsSatisfiedBy(const aCandidate: T): Boolean; override;

    /// <summary>Returns the rule evaluated first.</summary>
    function Left: ISpecification<T>;

    /// <summary>Returns the rule evaluated only when the left rule fails.</summary>
    function Right: ISpecification<T>;
  end;

  /// <summary>Accepts a candidate only when the underlying rule rejects it.</summary>
  TNotSpecification<T> = class(TSpecification<T>, INotSpecification<T>)
  private
    fInner: ISpecification<T>;
  public
    /// <summary>Creates a specification that reverses the result of the supplied rule.</summary>
    /// <param name="aInner">The specification to negate.</param>
    /// <exception cref="EEnsureError">The supplied specification is nil.</exception>
    constructor Create(const aInner: ISpecification<T>);

    /// <summary>Returns True if the candidate fails the underlying rule.</summary>
    /// <param name="aCandidate">The value to test.</param>
    function IsSatisfiedBy(const aCandidate: T): Boolean; override;

    /// <summary>Returns the original rule whose result this specification reverses.</summary>
    function Inner: ISpecification<T>;
  end;

  /// <summary>Wraps a Boolean function as a reusable specification that can be combined with other rules.</summary>
  TPredicateSpecification<T> = class(TSpecification<T>)
  private
    FPredicate: TConstPredicate<T>;
  public
    /// <summary>Creates a specification that uses the supplied predicate to test each candidate.</summary>
    /// <param name="aPredicate">A function that returns True for values to accept.</param>
    /// <exception cref="EEnsureError">The predicate is nil.</exception>
    constructor Create(const aPredicate: TConstPredicate<T>);

    /// <summary>Returns the result of applying the supplied predicate to the candidate.</summary>
    /// <param name="aCandidate">The value to test.</param>
    function IsSatisfiedBy(const aCandidate: T): Boolean; override;
  end;

implementation

{ TSpecification<T> }

{----------------------------------------------------------------------------------------------------------------------}
function TSpecification<T>.ToPredicate: TConstPredicate<T>;
begin
  var specification: ISpecification<T> := Self;

  Result :=
    function(const aCandidate: T): boolean
    begin
      Result := specification.IsSatisfiedBy(aCandidate);
    end;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TSpecification<T>.AndAlso(const aOther: ISpecification<T>): ISpecification<T>;
begin
  Result := TAndSpecification<T>.Create(ISpecification<T>(Self), aOther);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TSpecification<T>.OrElse(const aOther: ISpecification<T>): ISpecification<T>;
begin
  Result := TOrSpecification<T>.Create(ISpecification<T>(Self), aOther);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TSpecification<T>.NotThis: ISpecification<T>;
begin
  Result := TNotSpecification<T>.Create(ISpecification<T>(Self));
end;

{----------------------------------------------------------------------------------------------------------------------}
class function TSpecification<T>.FromPredicate(const aPredicate: TConstPredicate<T>): ISpecification<T>;
begin
  Result := TPredicateSpecification<T>.Create(APredicate);
end;

{ TAndSpecification<T> }

{----------------------------------------------------------------------------------------------------------------------}
constructor TAndSpecification<T>.Create(const aLeft, aRight: ISpecification<T>);
begin
  inherited Create;

  Ensure.IsTrue(Assigned(aLeft),  'Left specification is nil')
        .IsTrue(Assigned(aRight), 'Right specification is nil');

  fLeft  := aLeft;
  fRight := aRight;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TAndSpecification<T>.Left: ISpecification<T>;
begin
  Result := fLeft;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TAndSpecification<T>.Right: ISpecification<T>;
begin
  Result := fRight;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TAndSpecification<T>.IsSatisfiedBy(const aCandidate: T): Boolean;
begin
  if not fLeft.IsSatisfiedBy(aCandidate) then
    exit(false);

  Result := fRight.IsSatisfiedBy(aCandidate);
end;

{ TOrSpecification<T> }

{----------------------------------------------------------------------------------------------------------------------}
constructor TOrSpecification<T>.Create(const aLeft, aRight: ISpecification<T>);
begin
  inherited Create;

  Ensure.IsTrue(Assigned(aLeft), 'Left specification is nil')
        .IsTrue(Assigned(aRight), 'Right specification is nil');

  fLeft  := aLeft;
  fRight := aRight;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrSpecification<T>.Left: ISpecification<T>;
begin
  Result := fLeft;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrSpecification<T>.Right: ISpecification<T>;
begin
  Result := fRight;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrSpecification<T>.IsSatisfiedBy(const aCandidate: T): Boolean;
begin
  if fLeft.IsSatisfiedBy(aCandidate) then
    exit(true);

  Result := fRight.IsSatisfiedBy(aCandidate);
end;

{ TNotSpecification<T> }

{----------------------------------------------------------------------------------------------------------------------}
constructor TNotSpecification<T>.Create(const aInner: ISpecification<T>);
begin
  inherited Create;

  Ensure.IsTrue(Assigned(aInner), 'Inner specification is nil');

  fInner := aInner;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TNotSpecification<T>.Inner: ISpecification<T>;
begin
  Result := fInner;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TNotSpecification<T>.IsSatisfiedBy(const aCandidate: T): Boolean;
begin
  Result := not fInner.IsSatisfiedBy(aCandidate);
end;

{ TPredicateSpecification<T> }

{----------------------------------------------------------------------------------------------------------------------}
constructor TPredicateSpecification<T>.Create(const aPredicate: TConstPredicate<T>);
begin
  inherited Create;

  Ensure.IsTrue(Assigned(aPredicate), 'ToPredicate is nil');

  fPredicate := aPredicate;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TPredicateSpecification<T>.IsSatisfiedBy(const aCandidate: T): Boolean;
begin
  Result := fPredicate(aCandidate);
end;



end.

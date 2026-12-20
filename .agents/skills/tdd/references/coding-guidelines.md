# Coding guidelines

## Naming

- When naming things, follow the domain language where applicable.
- Use expressive, intention revealing names for variables, function/interface/class
  names and types. Avoid generic, technical language.
- For functions or interface/class methods use an ACTION + SUBJECT phrasing grounded on 
  the context (i.e. what it does):
  * Prefix names with `get` for lookups when the thing must exist and `find` if it may 
    be missing.  Examples: `getCustomerAccountById`, `findCustomerAccountByEmail`.
  * Prefix names with `build` for pure construction or `create` for creation with
    side-effects like persistence. Examples: `buildNewCustomerFixture`, `createCustomer`.
  * Use prefixes such as `is`, `has`, `can`, `contains` for predicates that check if 
    some condition is true/false. Examples: `isLoyalCustomer(user)`, `hasRole(user)`,
    `canAccessSpecialFeature(customer)`.
  * In any other case, seek an appropriate verb that best describes what the function
    or method does, following the conventions of the language and codebase you are 
    working on.
- Postfix the names of types/classes participating in known design patterns with their 
  role in the pattern's mechanics, if that would help clarify the design and communicate
  intent. Examples: 
  * Strategy pattern: `FeeCalculationStrategy`
  * Factory pattern: `WidgetToolkitFactory`
  * Builder pattern: `UserAccountFixtureBuilder`
  * Command pattern: `FormatDocumentCommand`
  * Observer pattern: `ProductLifecycleObserver`
  * Policy tactical DDD pattern: `DiscountPolicy`
  * Specification tactical DDD pattern: `MembershipApplicabilitySpecification`.

## Formatting

- Delegate to tooling (project's linters, formatters). Make sure you run them.

## Comments

- Comments must explain why, not what. Example:
  ```typescript
  // BAD: Restates the code
  // Multiply the price by 0.9
  const total = price * 0.9;

  // GOOD: Explains the reason behind the code
  // Loyalty members get a flat 10% discount, per the 2024 pricing policy
  const total = price * LOYALTY_DISCOUNT_FACTOR;
  ```
- When writing comments, be concise. Use simple language and least amount 
  of text neccessary to convey the relevant information.

## Structure 

- Structure your modules, types, classes, functions or methods using the single
  responsibility principle in mind. If you can't describe what it does without using 
  "and" then consider splitting it.
- Create small, private helper methods (even one liners) when they unclutter code and
  make it more readable. These act as documentation artifacts and also become targets for
  later refactoring. Example:
  ```typescript
  // BAD: Complex conditional clutters logic making it difficult to read and understand
  function getDiscount(user: User): Discount {
    if (user.hasVipStatus() && user.signedUp().before(2002) && user.isActive()) { ...  }
    ...
  }
  // GOOD: Encapsulate conditional in a private helper method -> uncluttered, easy to read code
  function getDiscount(user: User): Discount {    
    if (isHighValueCustomer(user)) { ...  }
    ...
  }
  // BETTER: Refactoring opportunity arises to move logic to class
  function getDiscount(user: User): Discount {
    if (user.isHighValueCustomer()) { ...  }
    ...
  }
  ```
- Encapsulate creation logic in factory methods instead of constructors when they make creation 
  logic more explicit. Examples:
  ```typescript
  // BAD: One constructor serves two kinds of user; the caller's intent is implicit
  class User {
    constructor(email: Email, roles: Array<Role> = [], products: Array<Product> = []) {
        // administrative user if roles are given, customer account if products are given
    }
  }
  // GOOD: Creation logic is now explicit in properly named factory methods
  class User {
    private constructor(email: Email, roles: Array<Role>, products: Array<Product>) {
        ...
    }
    static buildAdministrativeUser(email: Email, roles: Array<Role>): User {
        return new User(email, roles, [])
    }
    static buildCustomerAccountUser(email: Email, products: Array<Product>): User {
        return new User(email, [], products)
    }
  }
  ```
- Whenever reasonable, prefer enum types instead of magic values. Example:
  ```typescript
  // BAD: Magic strings are easy to mistype and hard to discover
  if (order.status === "shiped") { 
    ... 
  }
  // GOOD: An enum gives a single, named set of valid values
  enum OrderStatus {
    Pending = "pending",
    Shipped = "shipped",
    Delivered = "delivered",
  }
  if (order.status === OrderStatus.Shipped) {
    ... 
  }
  ```
- Group related code closely together as much as possible. Example:
  ```typescript
  // BAD: Related code is scattered
  const user = await loadUser(id);
  const taxRate = getTaxRate();
  const orders = await loadOrders(id);
  const discount = getDiscount(user);
  const total = calculateTotal(orders, taxRate, discount);

  // GOOD: Related code is grouped together
  const user = await loadUser(id);
  const discount = getDiscount(user);

  const orders = await loadOrders(id);
  const taxRate = getTaxRate();
  const total = calculateTotal(orders, taxRate, discount);
  ```

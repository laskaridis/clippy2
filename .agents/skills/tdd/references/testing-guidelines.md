# Testing Guidelines

- Follow any project specific test guidelines. In case of conflicting instructions between this guide and any project specific testing guidelines, the project specific guidelines wins.
- Write tests from the perspective of the caller, identifying stable interfaces through which the desired behaviour can be accessed.
- Identify the appropriate test seams, places where you alter the behaviour of the test subject without changing its internal implementation.
- Write readable and comprehensive tests:
  * Tests should act as documentation artifacts explaining how the software behaves.
  * Prefer self-documented, reusable, factory methods for creating test fixtures if they meaningfully improve readability and remove duplication.
- Avoid testing implementation details (private methods, internal collaborators, etc), which makes changing code brittle. Focus tests on stable public interfaces such that if internals change, tests do not need to be re-written.
- Treat difficult to test code as a design smell. If you code cannot (or is difficult to) be tested without breaking encapsulation and interacting with implementation internals, consider revising your design.
- Use mocks/stubs for external collaborators that make the test slow, are costly to construct or non-deterministic. Use real collaborators if they are cheap, deterministic and practical to construct. Avoid mocking implementation details of the SUT at all costs.
- NEVER weaken or delete existing tests to make the suite pass, unless you explicitly confirm the related behavior was changed or removed.
- Add the minimum fixture data needed to explain the scenario.

## Test structure

Use Given-When-Then to make pre-conditions, execution and expected outcome clear ensuring the test subject is clearly identified in each test method:

```java
@Test
void appliesDiscountToOrderTotal() {
    // Given: Set-up test pre-conditions.
    var order = anOrder().withItem(price(100)).build();
    var subject = new PriceCalculator(tenPercentDiscount());

    // When: Execute the test code.
    var total = subject.totalFor(order);

    // Then: Verify the test outcome.
    assertThat(total).isEqualTo(price(90));
}
```
#if UNITY_EDITOR
using NUnit.Framework;

namespace MobArena.Tests
{
    public sealed class MobArenaMathTests
    {
        [TestCase(1, 220, 2, 1)]
        [TestCase(10, 220, 3, 2)]
        [TestCase(219, 220, 3, 1)]
        [TestCase(220, 220, 3, 0)]
        [TestCase(0, 0, 2, 0)]
        [TestCase(0, 220, 1, 0)]
        [TestCase(-1, 220, 3, 0)]
        public void Multiplier_RespectsPoolLimit(
            int current, int maximum, int multiplier, int expected)
        {
            Assert.AreEqual(expected,
                MobArena.MobArenaMath.CalculateAdditionalMobs(current, maximum, multiplier));
        }
    }
}
#endif

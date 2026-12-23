namespace MobArena
{
    /// <summary>
    /// Pure gameplay rules that can be verified without starting a scene.
    /// </summary>
    public static class MobArenaMath
    {
        public static int CalculateAdditionalMobs(int currentCount, int maximumCount, int multiplier)
        {
            if (currentCount < 0 || maximumCount <= currentCount || multiplier <= 1)
                return 0;

            long requested = (long)multiplier - 1L;
            int available = maximumCount - currentCount;
            return requested > available ? available : (int)requested;
        }
    }
}

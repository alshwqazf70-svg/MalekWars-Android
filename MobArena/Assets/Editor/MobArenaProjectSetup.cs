#if UNITY_EDITOR
using UnityEditor;
using UnityEngine;

namespace MobArena.Editor
{
    /// <summary>
    /// Applies reproducible Android defaults when the project is opened in Unity.
    /// This does not trigger a build or require a local signing key.
    /// </summary>
    [InitializeOnLoad]
    internal static class MobArenaProjectSetup
    {
        static MobArenaProjectSetup()
        {
            EditorApplication.delayCall += ApplyDefaults;
        }

        private static void ApplyDefaults()
        {
            PlayerSettings.companyName = "Mob Arena Studio";
            PlayerSettings.productName = "Mob Arena";
            PlayerSettings.defaultInterfaceOrientation = UIOrientation.Portrait;
            PlayerSettings.SetApplicationIdentifier(
                BuildTargetGroup.Android, "com.mobarena.game");
            PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel23;
            PlayerSettings.Android.targetSdkVersion = AndroidSdkVersions.AndroidApiLevelAuto;
            PlayerSettings.Android.targetArchitectures =
                AndroidArchitecture.ARMv7 | AndroidArchitecture.ARM64;
            PlayerSettings.runInBackground = false;
        }
    }
}
#endif

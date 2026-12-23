using System.Collections.Generic;
using UnityEngine;

namespace MobArena
{
    /// <summary>
    /// Self-contained first-playable prototype. The scene is assembled at runtime
    /// so the mechanics can be tested before committing to authored art/levels.
    /// </summary>
    public sealed class MobArenaBootstrap : MonoBehaviour
    {
        private const int PoolCapacity = 320;
        private const int MaxActiveMobs = 220;
        private const float MobSpeed = 7.5f;
        private const float MinX = -4.0f;
        private const float MaxX = 4.0f;

        private readonly Queue<GameObject> _pool = new Queue<GameObject>();
        private readonly List<MobAgent> _active = new List<MobAgent>(MaxActiveMobs);
        private readonly List<GateData> _gates = new List<GateData>(4);

        private Transform _cannon;
        private Transform _base;
        private Camera _camera;
        private Material _mobMaterial;
        private float _fireCooldown;
        private float _baseHealth = 100f;
        private float _dragOffset;
        private bool _dragging;
        private bool _finished;
        private bool _won;
        private int _spawned;
        private int _defeated;

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.BeforeSceneLoad)]
        private static void CreatePrototype()
        {
            if (FindObjectOfType<MobArenaBootstrap>() != null) return;
            var root = new GameObject("MobArena_RuntimePrototype");
            DontDestroyOnLoad(root);
            root.AddComponent<MobArenaBootstrap>();
        }

        private void Awake()
        {
            Application.targetFrameRate = 60;
            Screen.orientation = ScreenOrientation.Portrait;
            BuildWorld();
            BuildPool();
        }

        private void BuildWorld()
        {
            _camera = new GameObject("PrototypeCamera").AddComponent<Camera>();
            _camera.transform.position = new Vector3(0f, 24f, -3f);
            _camera.transform.rotation = Quaternion.Euler(60f, 0f, 0f);
            _camera.orthographic = true;
            _camera.orthographicSize = 14f;
            _camera.backgroundColor = new Color(0.08f, 0.10f, 0.15f);
            _camera.clearFlags = CameraClearFlags.SolidColor;

            var lightObject = new GameObject("PrototypeLight");
            var light = lightObject.AddComponent<Light>();
            light.type = LightType.Directional;
            light.intensity = 1.15f;
            light.transform.rotation = Quaternion.Euler(50f, -25f, 0f);

            CreatePrimitive("ArenaFloor", PrimitiveType.Plane,
                new Vector3(0f, -0.25f, 5f), new Vector3(1.2f, 1f, 2.6f),
                new Color(0.18f, 0.28f, 0.22f));

            CreatePrimitive("PlayerLane", PrimitiveType.Cube,
                new Vector3(0f, -0.08f, -4f), new Vector3(8.5f, 0.12f, 8f),
                new Color(0.25f, 0.35f, 0.30f));

            _cannon = CreatePrimitive("PlayerCannon", PrimitiveType.Cylinder,
                new Vector3(0f, 0.45f, -8f), new Vector3(0.9f, 0.55f, 0.9f),
                new Color(0.20f, 0.55f, 0.95f)).transform;
            CreatePrimitive("CannonBarrel", PrimitiveType.Cube,
                new Vector3(0f, 0.95f, -7.5f), new Vector3(0.35f, 0.35f, 1.2f),
                new Color(0.55f, 0.75f, 1f), _cannon);

            AddGate("Gate_x2", -2.0f, 2.0f, 2, new Color(0.15f, 0.75f, 0.95f));
            AddGate("Gate_x3", 2.0f, 2.0f, 3, new Color(0.35f, 0.9f, 0.45f));
            AddGate("Gate_x2_B", -2.0f, 8.0f, 2, new Color(0.15f, 0.75f, 0.95f));
            AddGate("Gate_x3_B", 2.0f, 8.0f, 3, new Color(0.35f, 0.9f, 0.45f));

            _base = CreatePrimitive("EnemyBase", PrimitiveType.Cube,
                new Vector3(0f, 0.8f, 18f), new Vector3(4.5f, 1.6f, 1.8f),
                new Color(0.75f, 0.20f, 0.22f)).transform;
            CreatePrimitive("EnemyBaseCrown", PrimitiveType.Cube,
                new Vector3(0f, 1.75f, 18f), new Vector3(2.5f, 0.35f, 1.2f),
                new Color(0.95f, 0.55f, 0.18f), _base);

            CreatePrimitive("LeftBoundary", PrimitiveType.Cube,
                new Vector3(-4.35f, 0.35f, 5f), new Vector3(0.2f, 0.7f, 26f),
                new Color(0.12f, 0.18f, 0.16f));
            CreatePrimitive("RightBoundary", PrimitiveType.Cube,
                new Vector3(4.35f, 0.35f, 5f), new Vector3(0.2f, 0.7f, 26f),
                new Color(0.12f, 0.18f, 0.16f));
        }

        private void AddGate(string gateName, float x, float z, int multiplier, Color color)
        {
            var gate = CreatePrimitive(gateName, PrimitiveType.Cube,
                new Vector3(x, 0.55f, z), new Vector3(2.7f, 1.1f, 0.22f), color);
            gate.transform.localScale = new Vector3(2.7f, 1.1f, 0.22f);
            _gates.Add(new GateData(x, z, multiplier));
            // The visual panel is deliberately non-physical; crossing is handled
            // by deterministic position checks in MobAgent update.
        }

        private void BuildPool()
        {
            _mobMaterial = new Material(Shader.Find("Standard"));
            _mobMaterial.color = new Color(0.18f, 0.48f, 0.95f);
            for (int i = 0; i < PoolCapacity; i++)
            {
                var mob = GameObject.CreatePrimitive(PrimitiveType.Capsule);
                mob.name = "PooledMob";
                mob.transform.localScale = new Vector3(0.42f, 0.48f, 0.42f);
                mob.GetComponent<Collider>().enabled = false;
                mob.GetComponent<Renderer>().sharedMaterial = _mobMaterial;
                mob.SetActive(false);
                _pool.Enqueue(mob);
            }
        }

        private GameObject CreatePrimitive(string objectName, PrimitiveType type,
            Vector3 position, Vector3 scale, Color color, Transform parent = null)
        {
            var item = GameObject.CreatePrimitive(type);
            item.name = objectName;
            item.transform.position = position;
            item.transform.localScale = scale;
            if (parent != null) item.transform.SetParent(parent, true);
            var renderer = item.GetComponent<Renderer>();
            if (renderer != null)
            {
                var material = new Material(Shader.Find("Standard"));
                material.color = color;
                renderer.material = material;
            }
            return item;
        }

        private void Update()
        {
            if (_finished) return;
            HandleInput();
            _fireCooldown -= Time.deltaTime;
            if (IsFireHeld() && _fireCooldown <= 0f)
            {
                SpawnMob(_cannon.position.x, -7.0f);
                _fireCooldown = 0.16f;
            }

            for (int i = _active.Count - 1; i >= 0; i--)
            {
                var mob = _active[i];
                if (mob.Object == null || !mob.Object.activeSelf)
                {
                    _active.RemoveAt(i);
                    continue;
                }

                mob.Object.transform.position += Vector3.forward * (MobSpeed * Time.deltaTime);
                CheckGates(mob);

                if (mob.Object.transform.position.z >= 17.0f)
                {
                    _baseHealth = Mathf.Max(0f, _baseHealth - 1f);
                    _defeated++;
                    Recycle(mob);
                }
            }

            if (_baseHealth <= 0f)
            {
                _finished = true;
                _won = true;
            }
        }

        private void HandleInput()
        {
            if (Input.touchCount > 0)
            {
                var touch = Input.GetTouch(0);
                if (touch.phase == TouchPhase.Began)
                {
                    _dragging = true;
                    _dragOffset = _cannon.position.x - ScreenToWorldX(touch.position);
                }
                else if (touch.phase == TouchPhase.Moved && _dragging)
                {
                    MoveCannon(ScreenToWorldX(touch.position) + _dragOffset);
                }
                else if (touch.phase == TouchPhase.Ended || touch.phase == TouchPhase.Canceled)
                    _dragging = false;
                return;
            }

            if (Input.GetMouseButtonDown(0))
            {
                _dragging = true;
                _dragOffset = _cannon.position.x - ScreenToWorldX(Input.mousePosition);
            }
            if (Input.GetMouseButton(0) && _dragging)
                MoveCannon(ScreenToWorldX(Input.mousePosition) + _dragOffset);
            if (Input.GetMouseButtonUp(0)) _dragging = false;
            if (Input.GetKeyDown(KeyCode.R)) ResetRun();
        }

        private float ScreenToWorldX(Vector2 screen)
        {
            var ray = _camera.ScreenPointToRay(screen);
            var ground = new Plane(Vector3.up, Vector3.zero);
            return ground.Raycast(ray, out float distance)
                ? ray.GetPoint(distance).x
                : _cannon.position.x;
        }

        private void MoveCannon(float x)
        {
            var p = _cannon.position;
            p.x = Mathf.Clamp(x, MinX, MaxX);
            _cannon.position = p;
            var barrel = _cannon.Find("CannonBarrel");
            if (barrel != null) barrel.position = new Vector3(p.x, 0.95f, -7.5f);
        }

        private bool IsFireHeld()
        {
            if (Input.touchCount > 0) return true;
            return Input.GetMouseButton(0) || Input.GetKey(KeyCode.Space);
        }

        private void SpawnMob(float x, float z)
        {
            if (_active.Count >= MaxActiveMobs || _pool.Count == 0) return;
            var mob = _pool.Dequeue();
            mob.transform.position = new Vector3(x, 0.48f, z);
            mob.SetActive(true);
            var agent = new MobAgent(mob, 0);
            _active.Add(agent);
            _spawned++;
        }

        private void CheckGates(MobAgent mob)
        {
            if (mob.GateIndex >= _gates.Count) return;
            var gate = _gates[mob.GateIndex];
            var p = mob.Object.transform.position;
            if (p.z < gate.Z) return;

            if (Mathf.Abs(p.x - gate.X) <= 1.35f)
            {
                int extras = MobArenaMath.CalculateAdditionalMobs(
                    _active.Count, MaxActiveMobs, gate.Multiplier);
                for (int i = 0; i < extras; i++)
                {
                    float spread = (i - (extras - 1) * 0.5f) * 0.32f;
                    SpawnMobFromGate(Mathf.Clamp(p.x + spread, MinX, MaxX),
                        p.z - 0.18f, mob.GateIndex + 1);
                }
            }
            mob.GateIndex++;
        }

        private void SpawnMobFromGate(float x, float z, int nextGateIndex)
        {
            if (_active.Count >= MaxActiveMobs || _pool.Count == 0) return;
            var go = _pool.Dequeue();
            go.transform.position = new Vector3(x, 0.48f, z);
            go.SetActive(true);
            _active.Add(new MobAgent(go, nextGateIndex));
            _spawned++;
        }

        private void Recycle(MobAgent agent)
        {
            _active.Remove(agent);
            var go = agent.Object;
            go.SetActive(false);
            if (_pool.Count < PoolCapacity) _pool.Enqueue(go);
            else Destroy(go);
        }

        private void ResetRun()
        {
            for (int i = _active.Count - 1; i >= 0; i--)
            {
                var agent = _active[i];
                if (agent.Object != null)
                {
                    agent.Object.SetActive(false);
                    _pool.Enqueue(agent.Object);
                }
            }
            _active.Clear();
            _baseHealth = 100f;
            _spawned = 0;
            _defeated = 0;
            _finished = false;
            _won = false;
        }

        private void OnGUI()
        {
            var old = GUI.color;
            GUI.color = Color.white;
            GUI.Box(new Rect(12, 12, 230, 94),
                "MOB ARENA  |  PROTOTYPE\nBase HP: " + _baseHealth.ToString("0") +
                "\nMobs fired: " + _spawned + "\nMobs hit base: " + _defeated);
            GUI.Box(new Rect(12, Screen.height - 54, Screen.width - 24, 40),
                "DRAG TO MOVE  •  HOLD TO FIRE");
            if (_finished)
            {
                GUI.Box(new Rect(Screen.width * 0.25f, Screen.height * 0.42f,
                    Screen.width * 0.5f, 100),
                    _won ? "VICTORY!  Enemy base destroyed." : "DEFEAT");
                if (GUI.Button(new Rect(Screen.width * 0.35f, Screen.height * 0.42f + 60,
                    Screen.width * 0.3f, 42), "PLAY AGAIN"))
                    ResetRun();
            }
            GUI.color = old;
        }

        private sealed class MobAgent
        {
            public readonly GameObject Object;
            public int GateIndex;

            public MobAgent(GameObject gameObject, int nextGateIndex)
            {
                Object = gameObject;
                GateIndex = nextGateIndex;
            }
        }

        private readonly struct GateData
        {
            public readonly float X;
            public readonly float Z;
            public readonly int Multiplier;

            public GateData(float x, float z, int multiplier)
            {
                X = x;
                Z = z;
                Multiplier = multiplier;
            }
        }
    }
}

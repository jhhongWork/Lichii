# Ocarina of Time, after the first plays of the third v7 (2026-12-31). Runs on the source of build-650 after the
# steps of nnk-build.yml, which fetches this file from beside itself.
# 1. FSR 4 on AMD's driver draws the scene without the sub-pixel shake: with it the hat and the sword flickered by day.
# 2. The picture beside the item page of the pause menu is not dropped by the texture cache's collector (#2056).
# 3. The grass motion takes only the programs that read the pool alone, with three corners or six for four triangles.
# 4. The motion of every skinned mesh drawn like Link's body, not of the body alone.
# 5. FSR 4 on Intel graphics through fsr4-vk. 6. No motion for single grass blades.
# 7. Test switches for the grass on Intel's built-in graphics (EDEN_NX2_ARC_TEST).
# 8. More of those switches (width32, demote, shuffle) and a frame dump of frames in a row.
param([string]$Root = $env:GITHUB_WORKSPACE)
$ErrorActionPreference = 'Stop'
$enc = New-Object Text.UTF8Encoding $false
function Read-Source($path) { [IO.File]::ReadAllText("$Root/src/$path") }
function Save-Source($path, $text) { [IO.File]::WriteAllText("$Root/src/$path", $text, $enc) }
function Swap-Text($text, $old, $new, $times = 1) {
    $old = $old -replace "`r", ''
    $new = $new -replace "`r", ''
    $found = ([regex]::Matches($text, [regex]::Escape($old))).Count
    if ($found -ne $times) { throw "expected $times, found $found : $old" }
    $text.Replace($old, $new)
}

# ---- 2. the menu picture
$path = 'video_core/texture_cache/texture_cache.h'
$text = Read-Source $path
$text = Swap-Text $text @'
using namespace Common::Literals;
'@ @'
using namespace Common::Literals;

/// The picture beside the item page of Ocarina of Time's pause menu: 1120x1333, or 840x1000 in
/// handheld mode. The game draws it once and shows it for as long as the page is open. Dropped by
/// the collector in between, it came back as whatever the memory held (#2056).
[[nodiscard]] inline bool IsOcarinaMenuPicture(const ImageBase& image) {
    const auto& size = image.info.size;
    return image.info.format == PixelFormat::B10G11R11_FLOAT && size.width >= 600 &&
           size.width <= 2400 && size.height > size.width && size.height * 2 < size.width * 3 &&
           size.depth == 1 && image.info.resources.levels == 1 &&
           image.info.resources.layers == 1 &&
           Settings::GetCurrentProgramID() == 0x0400486024DEC000ULL;
}

inline void NoteOcarinaMenuPicture(const char* what, const ImageBase& image) {
    static std::atomic<u32> noted{};
    if (noted.fetch_add(1, std::memory_order_relaxed) < 48) {
        LOG_INFO(HW_GPU, "Ocarina menu picture {}: {}x{} at {:#x}, flags {:#x}", what,
                 image.info.size.width, image.info.size.height, image.gpu_addr,
                 static_cast<u32>(image.flags));
    }
}
'@
$text = Swap-Text $text @'
            (evict_bad_overlaps && False(image.flags & ImageFlagBits::BadOverlap))) {
            return false;
        }
'@ @'
            (evict_bad_overlaps && False(image.flags & ImageFlagBits::BadOverlap))) {
            return false;
        }
        if (!out_of_memory && True(image.flags & ImageFlagBits::GpuModified) &&
            False(image.flags & ImageFlagBits::Remapped) && IsOcarinaMenuPicture(image)) {
            // Asked every frame while the picture is old: a few lines are enough.
            static u32 kept{};
            if (kept < 4800 && kept++ % 600 == 0) {
                NoteOcarinaMenuPicture("kept", image);
            }
            return false;
        }
'@
$text = Swap-Text $text @'
                            ImageFlagBits::Unbacked))) {
        return;
    }
    if (Common::DkbFrameTrace::Enabled()) {
        static u64 marked{};
'@ @'
                            ImageFlagBits::Unbacked))) {
        return;
    }
    if (IsOcarinaMenuPicture(image)) {
        NoteOcarinaMenuPicture("dropped", image);
    }
    if (Common::DkbFrameTrace::Enabled()) {
        static u64 marked{};
'@
$text = Swap-Text $text @'
            const bool upload = WritebackSwitches::UploadStale();
'@ @'
            const bool menu_picture = IsOcarinaMenuPicture(image);
            if (menu_picture) {
                NoteOcarinaMenuPicture("made over dropped bytes", image);
            }
            const bool upload = WritebackSwitches::UploadStale() || menu_picture;
'@
Save-Source $path $text

# ---- 3. the grass programs
$path = 'video_core/renderer_vulkan/vk_graphics_pipeline.h'
$text = Read-Source $path
$text = Swap-Text $text @'
        u32 vertices{};
        u32 primitives{};
        for (u32 stage = 0; stage < 2; ++stage) {
'@ @'
        u32 vertices{};
        u32 primitives{};
        u32 buffers{};
        for (u32 stage = 0; stage < 2; ++stage) {
'@
$text = Swap-Text $text @'
                    found = OcarinaTurfBinding{stage, index, false};
                }
                ++index;
            }
        }
        if (found) {
'@ @'
                    found = OcarinaTurfBinding{stage, index, false};
                }
                ++index;
                ++buffers;
            }
        }
        // Other programs have their data at the same place: they read more than that one buffer, or
        // make other shapes.
        if (buffers != 1 || primitives == 0 ||
            (vertices != primitives * 3 && vertices * 2 != primitives * 3)) {
            return std::nullopt;
        }
        if (found) {
'@
Save-Source $path $text

# ---- 4. the characters, in the upscaler
$path = 'video_core/renderer_vulkan/vk_ocarina_camera_motion.h'
$text = Read-Source $path
$text = Swap-Text $text 'const OcarinaActorMesh& mesh,' 'std::span<const OcarinaActorMesh> meshes,'
$text = Swap-Text $text @"
    [[nodiscard]] bool EvaluationFailed() const;

"@ @"
    [[nodiscard]] bool EvaluationFailed() const;
    /// FSR 4 makes the picture, not one of the upscalers that take over when it fails.
    [[nodiscard]] bool UsesFsr4() const;

"@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/vk_ocarina_camera_motion.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
                const ActorOverlay* overlay, const OcarinaTurfMotion* turf,
                const OcarinaTurfMotion::Frame* turf_frame) {
        scheduler.Record([this, descriptors, parameters, motion, size, overlay, turf, turf_frame]
'@ @'
                const std::vector<std::unique_ptr<ActorOverlay>>* overlays,
                const OcarinaTurfMotion* turf, const OcarinaTurfMotion::Frame* turf_frame) {
        scheduler.Record([this, descriptors, parameters, motion, size, overlays, turf, turf_frame]
'@
$text = Swap-Text $text @'
            if (overlay) {
                overlay->Draw(cmdbuf);
            }
'@ @'
            if (overlays) {
                const VkMemoryBarrier between_overlays{
                    .sType = VK_STRUCTURE_TYPE_MEMORY_BARRIER,
                    .srcAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT,
                    .dstAccessMask = VK_ACCESS_COLOR_ATTACHMENT_READ_BIT |
                                     VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT,
                };
                for (const auto& overlay : *overlays) {
                    overlay->Draw(cmdbuf);
                    cmdbuf.PipelineBarrier(VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT,
                                           VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT, 0,
                                           between_overlays);
                }
            }
'@
$text = Swap-Text $text @'
    std::unique_ptr<ActorOverlay> overlay;
'@ @'
    std::vector<std::unique_ptr<ActorOverlay>> overlays;
'@
$text = Swap-Text $text @"
bool OcarinaUpscaler::EvaluationFailed() const {

"@ @"
bool OcarinaUpscaler::UsesFsr4() const {
    return impl->UsesFsr4();
}

bool OcarinaUpscaler::EvaluationFailed() const {

"@
$text = Swap-Text $text 'const OcarinaActorMesh& mesh, VkImage depth_image, u64 frame,' 'std::span<const OcarinaActorMesh> meshes, VkImage depth_image, u64 frame,'
$text = Swap-Text $text @'
    const ActorTransforms actor_transforms{
        current, history_camera, mesh.current_origin, mesh.previous_origin,
        {static_cast<f32>(extent.width), static_cast<f32>(extent.height)}, jitter,
    };
    // Without Link's pose (dialogue, cutscenes, first person) the motion comes from the camera alone.
    const ActorOverlay* active_overlay = nullptr;
    if (!mesh.indices.empty()) {
        if (!state.actor_shared) {
            state.actor_shared = std::make_unique<ActorOverlayShared>(state.device);
        }
        if (!resources.overlay ||
            !resources.overlay->Update(state.device, mesh, actor_transforms, depth, sampler)) {
            resources.overlay = std::make_unique<ActorOverlay>(
                state.device, state.allocator, *state.actor_shared, mesh, actor_transforms, depth,
                sampler, *resources.motion_view, extent);
        }
        active_overlay = resources.overlay.get();
    }
'@ @'
    // Without a pose (first person, loading) the motion comes from the camera alone.
    if (!meshes.empty()) {
        if (!state.actor_shared) {
            state.actor_shared = std::make_unique<ActorOverlayShared>(state.device);
        }
        // The slot is free, so what it drew last time can be used again or go.
        std::vector<std::unique_ptr<ActorOverlay>> overlays;
        overlays.reserve(meshes.size());
        for (const OcarinaActorMesh& mesh : meshes) {
            const ActorTransforms actor_transforms{
                current, history_camera, mesh.current_origin, mesh.previous_origin,
                {static_cast<f32>(extent.width), static_cast<f32>(extent.height)}, jitter,
            };
            std::unique_ptr<ActorOverlay> overlay;
            for (auto& used : resources.overlays) {
                if (used && used->Update(state.device, mesh, actor_transforms, depth, sampler)) {
                    overlay = std::move(used);
                    break;
                }
            }
            if (!overlay) {
                overlay = std::make_unique<ActorOverlay>(
                    state.device, state.allocator, *state.actor_shared, mesh, actor_transforms,
                    depth, sampler, *resources.motion_view, extent);
            }
            overlays.push_back(std::move(overlay));
        }
        resources.overlays = std::move(overlays);
    }
    const auto* const active_overlays = meshes.empty() ? nullptr : &resources.overlays;
'@
$text = Swap-Text $text '*resources.motion, extent, active_overlay, state.turf.get(),' '*resources.motion, extent, active_overlays, state.turf.get(),'
Save-Source $path $text

# ---- 1. and 4. in the rasterizer
$path = 'video_core/renderer_vulkan/vk_rasterizer.h'
$text = Read-Source $path
$text = Swap-Text $text 'class RasterizerVulkan final :' "struct OcarinaActorMesh;`n`nclass RasterizerVulkan final :"
$text = Swap-Text $text @'
    void ReadOcarinaActor(struct OcarinaActorMesh& mesh);
'@ @'
    void ReadOcarinaActors(std::vector<OcarinaActorMesh>& meshes);
'@
$text = Swap-Text $text @'
        s32 base_vertex{};
        std::array<f32, 4> origin{};
        std::array<f32, 280 * 12> bones{};
    } oot_actor, oot_previous_actor;
'@ @'
        s32 base_vertex{};
        u32 index_count{};
        std::array<f32, 4> origin{};
        std::array<f32, 280 * 12> bones{};

        /// Another pass over the same mesh in the same frame (depth, shadow, colour).
        [[nodiscard]] bool SameDraw(const OcarinaActorPose& other) const {
            return SameMesh(other) && origin == other.origin;
        }
        [[nodiscard]] bool SameMesh(const OcarinaActorPose& other) const {
            return channel == other.channel && vertex == other.vertex &&
                   indices == other.indices && base_vertex == other.base_vertex &&
                   index_count == other.index_count;
        }
    };
    static constexpr size_t MAX_OOT_ACTORS = 24;
    /// The indices of Link's body, which is taken however many others were drawn before it.
    static constexpr u32 OOT_LINK_INDICES = 9702;
    /// The skinned meshes of the last two frames that had any.
    std::vector<OcarinaActorPose> oot_actors;
    std::vector<OcarinaActorPose> oot_previous_actors;
'@
$text = Swap-Text $text @'
    bool oot_back_actor_captured{};
'@ @'
    /// The meshes the back took this frame, without their bones.
    struct OcarinaActorKey {
        GPUVAddr vertex{};
        GPUVAddr indices{};
        s32 base_vertex{};
        u32 index_count{};
        std::array<f32, 4> origin{};
        bool operator==(const OcarinaActorKey&) const = default;
    };
    std::vector<OcarinaActorKey> oot_back_actors;
    std::vector<u64> oot_surveyed_programs; ///< of the vertex stage, each logged once
    [[nodiscard]] bool MayDrawOcarinaActor() const;
    void SurveyOcarinaProgram(u64 shader_hash);
    bool ReadOcarinaActor(const OcarinaActorPose& now, const OcarinaActorPose& before,
                          OcarinaActorMesh& mesh);
'@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/vk_rasterizer.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
                const bool want_actor =
                    !oot_back_actor_captured && is_indexed &&
                    pipeline->ShaderHashes()[1] == 0x28c6e527634f814aULL;
'@ @'
                const bool want_actor = is_indexed && MayDrawOcarinaActor();
                if (is_indexed) {
                    SurveyOcarinaProgram(pipeline->ShaderHashes()[1]);
                }
'@
$text = Swap-Text $text @'
    oot_back_actor_captured = false;
'@ @'
    oot_back_actors.clear();
'@
$text = Swap-Text $text @'
    if (shader_hash == 0x28c6e527634f814aULL && is_indexed && !is_indirect &&
        oot_actor.frame != render_trace_frame) {
        if (const auto actor = CaptureOcarinaActor()) {
            ApplyOcarinaActor(*actor);
        }
    }
}
'@ @'
    static_cast<void>(shader_hash);
    if (is_indexed && !is_indirect && MayDrawOcarinaActor()) {
        if (const auto actor = CaptureOcarinaActor()) {
            ApplyOcarinaActor(*actor);
        }
    }
}
'@
$text = Swap-Text $text @'
    oot_previous_actor = oot_actor;
    oot_actor = pose;
    oot_actor.frame = render_trace_frame;
}
'@ @'
    if (oot_actors.empty() || oot_actors.front().frame != render_trace_frame) {
        std::swap(oot_previous_actors, oot_actors);
        oot_actors.clear();
    }
    if ((oot_actors.size() >= MAX_OOT_ACTORS && pose.index_count != OOT_LINK_INDICES) ||
        std::ranges::any_of(oot_actors, [&](const auto& other) { return other.SameDraw(pose); })) {
        return;
    }
    oot_actors.push_back(pose);
    oot_actors.back().frame = render_trace_frame;
}

/// A draw with the vertex layout of Link's body: 48 bytes a vertex, in triangles. The target is
/// wide, as the scene's are: the shadow maps are not.
bool RasterizerVulkan::MayDrawOcarinaActor() const {
    const auto& regs = maxwell3d->regs;
    const auto& draw = maxwell3d->draw_manager.draw_state;
    const auto& stream = regs.vertex_streams[0];
    const bool clip_set = regs.surface_clip.width != 0 && regs.surface_clip.height != 0;
    const u32 width = clip_set ? u32{regs.surface_clip.width} : u32{regs.rt[0].width};
    const u32 height = clip_set ? u32{regs.surface_clip.height} : u32{regs.rt[0].height};
    return draw.topology == Maxwell::PrimitiveTopology::Triangles &&
           draw.index_buffer.count >= 36 && draw.index_buffer.count <= 60000 &&
           draw.index_buffer.count % 3 == 0 && draw.index_buffer.FormatSizeInBytes() == 2 &&
           stream.IsEnabled() && stream.stride == 48 && regs.zeta_enable != 0 && width >= 640 &&
           width * 3 >= height * 4;
}

/// Logs each vertex program of the scene once, with its first draw: which ones draw the hats, the
/// swords and the other characters cannot be told without it.
void RasterizerVulkan::SurveyOcarinaProgram(u64 shader_hash) {
    if (shader_hash == 0 || oot_surveyed_programs.size() >= 96) {
        return;
    }
    const auto& regs = maxwell3d->regs;
    if (regs.rt[0].format != Tegra::RenderTargetFormat::B10G11R11_FLOAT || regs.zeta_enable == 0 ||
        regs.rt[0].width < 1280 ||
        std::ranges::find(oot_surveyed_programs, shader_hash) != oot_surveyed_programs.end()) {
        return;
    }
    oot_surveyed_programs.push_back(shader_hash);
    std::string text;
    for (u32 location = 0; location < 12; ++location) {
        const auto& attrib = regs.vertex_attrib_format[location];
        if (attrib.constant) {
            continue;
        }
        text += fmt::format(" {}:{}+{}/{}", location, static_cast<u32>(attrib.buffer),
                            static_cast<u32>(attrib.offset),
                            static_cast<u32>(MaxwellToVK::VertexFormat(device, attrib.type,
                                                                      attrib.size)));
    }
    text += " |";
    const auto& banks = maxwell3d->state.shader_stages[0].const_buffers;
    for (u32 bank = 1; bank < 10; ++bank) {
        if (banks[bank].enabled) {
            text += fmt::format(" c{}={}", bank, static_cast<u32>(banks[bank].size));
        }
    }
    LOG_INFO(Render_Vulkan, "Ocarina vertex program {:016x}: {} indices, stride {}, inputs{}",
             shader_hash, static_cast<u32>(maxwell3d->draw_manager.draw_state.index_buffer.count),
             static_cast<u32>(regs.vertex_streams[0].stride), text);
}
'@
$text = Swap-Text $text @'
    if (facts.actor && oot_actor.frame != render_trace_frame) {
'@ @'
    if (facts.actor) {
'@
$text = Swap-Text $text @'
    if (shader_hash == 0x28c6e527634f814aULL && is_indexed && !is_indirect &&
        !oot_back_actor_captured) {
        if (auto actor = CaptureOcarinaActor()) {
            oot_back_actor_captured = true;
            take().actor = std::make_unique<OcarinaActorPose>(std::move(*actor));
        }
    }
'@ @'
    static_cast<void>(shader_hash);
    if (is_indexed && !is_indirect && MayDrawOcarinaActor() &&
        (oot_back_actors.size() < MAX_OOT_ACTORS ||
         maxwell3d->draw_manager.draw_state.index_buffer.count == OOT_LINK_INDICES)) {
        if (auto actor = CaptureOcarinaActor()) {
            const OcarinaActorKey drawn{actor->vertex, actor->indices, actor->base_vertex,
                                        actor->index_count, actor->origin};
            if (std::ranges::find(oot_back_actors, drawn) == oot_back_actors.end()) {
                oot_back_actors.push_back(drawn);
                take().actor = std::make_unique<OcarinaActorPose>(std::move(*actor));
            }
        }
    }
'@
$text = Swap-Text $text @'
    if (draw.index_buffer.count != 9702 || draw.index_buffer.FormatSizeInBytes() != 2 ||
        !stream.IsEnabled() || stream.stride != 48 || regs.vertex_stream_instances.IsInstancingEnabled(0)) {
        return std::nullopt;
    }
'@ @'
    if (!MayDrawOcarinaActor() || regs.vertex_stream_instances.IsInstancingEnabled(0)) {
        return std::nullopt;
    }
'@
$text = Swap-Text $text @'
        .base_vertex = static_cast<s32>(draw.base_index),
    };
    bool origin_found{}, bones_found{};
'@ @'
        .base_vertex = static_cast<s32>(draw.base_index),
        .index_count = draw.index_buffer.count,
    };
    bool origin_found{}, bones_found{};
'@
$text = Swap-Text $text @'
/// Read the shared mesh only when both poses refer to the same vertex and index buffers.
void RasterizerVulkan::ReadOcarinaActor(OcarinaActorMesh& mesh) {
    const auto& now = oot_actor;
    const auto& before = oot_previous_actor;
    if (now.frame != render_trace_frame || before.frame + 1 != now.frame ||
        now.channel != gpu_memory || before.channel != now.channel || now.vertex != before.vertex ||
        now.indices != before.indices || now.base_vertex != before.base_vertex) {
        return;
    }
'@ @'
/// The meshes drawn this frame and the one before. Of several characters with the same mesh the
/// nearest one of the frame before is taken. Where another program moves the vertices in another
/// way, the depth comparison of ocarina_actor_motion.frag leaves its pixels out.
void RasterizerVulkan::ReadOcarinaActors(std::vector<OcarinaActorMesh>& meshes) {
    const bool noted = render_trace_frame % 600 == 0;
    const bool drawn = !oot_actors.empty() && oot_actors.front().frame == render_trace_frame;
    const bool followed = drawn && !oot_previous_actors.empty() &&
                          oot_previous_actors.front().frame + 1 == render_trace_frame;
    std::string text;
    if (followed) {
        size_t bytes = 0;
        for (const OcarinaActorPose& now : oot_actors) {
            const OcarinaActorPose* before = nullptr;
            f32 nearest = 0.0f;
            for (const OcarinaActorPose& other : oot_previous_actors) {
                if (!now.SameMesh(other)) {
                    continue;
                }
                f32 distance = 0.0f;
                for (size_t axis = 0; axis < 3; ++axis) {
                    const f32 step = now.origin[axis] - other.origin[axis];
                    distance += step * step;
                }
                if (before == nullptr || distance < nearest) {
                    before = &other;
                    nearest = distance;
                }
            }
            OcarinaActorMesh mesh{};
            const bool read = before != nullptr &&
                              (bytes < 6'000'000 || now.index_count == OOT_LINK_INDICES) &&
                              ReadOcarinaActor(now, *before, mesh);
            if (noted) {
                text += fmt::format(" {}{}", now.index_count, read ? "" : "(left out)");
            }
            if (read) {
                bytes += mesh.vertices.size() + mesh.indices.size() * sizeof(u16);
                meshes.push_back(std::move(mesh));
            }
        }
    }
    if (noted) {
        LOG_INFO(Render_Vulkan, "Ocarina characters with motion: frame={} {} of {} meshes:{}",
                 render_trace_frame, meshes.size(), drawn ? oot_actors.size() : 0, text);
    }
}

/// Read the shared mesh of two poses that refer to the same vertex and index buffers.
bool RasterizerVulkan::ReadOcarinaActor(const OcarinaActorPose& now,
                                        const OcarinaActorPose& before, OcarinaActorMesh& mesh) {
    if (now.channel != gpu_memory) {
        return false;
    }
'@
$text = Swap-Text $text @'
    constexpr size_t index_count = 9702;
    constexpr size_t stride = 48;
    std::vector<u16> indices(index_count);
    if (!read(now.indices, indices.data(), indices.size() * sizeof(u16))) {
        return;
    }
'@ @'
    constexpr size_t stride = 48;
    std::vector<u16> indices(now.index_count);
    if (!read(now.indices, indices.data(), indices.size() * sizeof(u16))) {
        return false;
    }
'@
$text = Swap-Text $text @'
    if (first < 0 || first > (1 << 20) || vertex_count > 16384) {
        return;
    }
    std::vector<u8> vertices(vertex_count * stride);
    if (!read(now.vertex + first * stride, vertices.data(), vertices.size())) {
        return;
    }
'@ @'
    if (first < 0 || first > (1 << 20) || vertex_count > 32768) {
        return false;
    }
    std::vector<u8> vertices(vertex_count * stride);
    if (!read(now.vertex + first * stride, vertices.data(), vertices.size())) {
        return false;
    }
'@
$text = Swap-Text $text @'
    mesh = {std::move(vertices), std::move(indices), now.origin, before.origin, now.bones, before.bones};
}
'@ @'
    mesh = {std::move(vertices), std::move(indices), now.origin, before.origin, now.bones, before.bones};
    return true;
}
'@
$text = Swap-Text $text @'
    OcarinaActorMesh mesh{};
    ReadOcarinaActor(mesh);
'@ @'
    std::vector<OcarinaActorMesh> meshes;
    ReadOcarinaActors(meshes);
'@
$text = Swap-Text $text 'oot_motion.previous, mesh, depth.ImageHandle(),' 'oot_motion.previous, meshes, depth.ImageHandle(),'
$text = Swap-Text $text @'
                if (choice != "off") {
                    want = VideoCommon::OcarinaJitter(index, truncated_edges);
                }
'@ @'
                // FSR 4 draws a clean picture without the offsets, and with them the hat and the
                // sword of Link flickered in the sun (RX 7600M XT). "on" keeps them there.
                // Where FSR 3.1 or XeSS took over, they get them.
                const bool steady = choice.empty() && oot_live_dlss && oot_live_dlss->UsesFsr4();
                if (choice != "off" && !steady) {
                    want = VideoCommon::OcarinaJitter(index, truncated_edges);
                }
'@
# What the grass programs were given, a few times: the places of these words are not proven on this base.
$text = Swap-Text $text @'
    if (pool.Capacity() == 0 || pool.prefix % sizeof(u32) != 0) {
        return std::nullopt;
    }
    return pool;
'@ @'
    if (pool.Capacity() == 0 || pool.prefix % sizeof(u32) != 0) {
        return std::nullopt;
    }
    static std::atomic<u32> seen{};
    if (const u32 count = seen.fetch_add(1, std::memory_order_relaxed);
        count < 6 || (count % 4096 == 0 && count < 65536)) {
        LOG_INFO(Render_Vulkan,
                 "Ocarina grass pool {:#x} {}: room {}, eye ({:.2f} {:.2f} {:.2f}), origin ({:.2f} "
                 "{:.2f} {:.2f}), shape ({:.4f} {:.4f} {:.4f}), cut {:.2f}",
                 pool.address, pool.ribbon ? "ribbons" : "triangles", pool.Capacity(), pool.eye[0],
                 pool.eye[1], pool.eye[2], pool.origin[0], pool.origin[1], pool.origin[2],
                 pool.shape[0], pool.shape[1], pool.shape[2], pool.cut);
    }
    return pool;
'@
Save-Source $path $text
'Ocarina: steady FSR 4, kept menu picture, exact grass programs, motion of all skinned meshes'

# ---- 5. FSR 4 on Intel graphics, through fsr4-vk (github.com/Astyyyyy/fsr4-vk), whose library this build brings
$path = 'video_core/fsr4_support.h'
$text = Read-Source $path
$text = Swap-Text $text @'
    u32 device_id;
    bool radv;
'@ @'
    u32 device_id;
    bool radv;
    /// Intel's own driver on Windows, where this build brings the port's library.
    bool intel_windows;
'@
$text = Swap-Text $text @'
    if (!IsFsr4PortGpu(device.vendor_id, device.device_id, device.radv,
                       device.mixed_dot4_accelerated)) {
'@ @'
    if (device.intel_windows) {
        if (!device.mixed_dot4_accelerated) {
            return {std::nullopt, "no accelerated mixed 4x8-bit dot products"};
        }
    } else if (!IsFsr4PortGpu(device.vendor_id, device.device_id, device.radv,
                              device.mixed_dot4_accelerated)) {
'@
Save-Source $path $text

$path = 'video_core/vulkan_common/ffx_files.h'
$text = Read-Source $path
$text = Swap-Text $text @'
/// Where the port is: in the package's lib folder (<exe dir>/../lib), else in Folder() for builds
/// without it. Empty when in neither.
[[nodiscard]] std::filesystem::path PortLibrary();
#endif
'@ @'
/// Where the port is: in the package's lib folder (<exe dir>/../lib), else in Folder() for builds
/// without it. Empty when in neither.
[[nodiscard]] std::filesystem::path PortLibrary();
#elif defined(_WIN32)
/// The same port for Intel graphics, under a name of its own: AMD's file has the port's.
inline constexpr std::string_view PORT_LIBRARY = "fsr4-vk.dll";

/// The port beside the program, or empty when it isn't there.
[[nodiscard]] std::filesystem::path PortLibrary();
#endif
'@
Save-Source $path $text

$path = 'video_core/vulkan_common/ffx_runtime.h'
$text = Read-Source $path
$text = Swap-Text $text @'
[[nodiscard]] std::shared_ptr<const Api> Acquire();
'@ @'
[[nodiscard]] std::shared_ptr<const Api> Acquire();

/// The fsr4-vk port (PortLibrary), or null when it isn't there or doesn't load. On Windows it stays
/// loaded once it is.
#ifdef _WIN32
[[nodiscard]] std::shared_ptr<const Api> AcquirePort();
#else
[[nodiscard]] inline std::shared_ptr<const Api> AcquirePort() {
    return Acquire();
}
#endif
'@
Save-Source $path $text

$path = 'video_core/vulkan_common/ffx_runtime.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
#else

bool IsSignedByAmd(const std::filesystem::path&) {
    return false;
}
'@ @'
std::filesystem::path PortLibrary() {
    static const std::filesystem::path file = [] {
        std::wstring program(32768, L'\0');
        program.resize(GetModuleFileNameW(nullptr, program.data(),
                                          static_cast<DWORD>(program.size())));
        return std::filesystem::path{program}.parent_path() / PORT_LIBRARY;
    }();
    std::error_code ec;
    return std::filesystem::is_regular_file(file, ec) ? file : std::filesystem::path{};
}

std::shared_ptr<const Api> AcquirePort() {
    static const std::shared_ptr<const Api> port = []() -> std::shared_ptr<const Api> {
        const std::filesystem::path path = PortLibrary();
        if (path.empty()) {
            LOG_INFO(Render_Vulkan, "FSR 4: {} is not beside the program", PORT_LIBRARY);
            return nullptr;
        }
        const HMODULE module =
            LoadLibraryExW(path.c_str(), nullptr,
                           LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
        if (!module) {
            LOG_WARNING(Render_Vulkan, "FSR 4: {} doesn't load (error {})", PORT_LIBRARY,
                        GetLastError());
            return nullptr;
        }
        auto api = std::make_shared<Api>();
        api->create_context =
            reinterpret_cast<PfnFfxCreateContext>(GetProcAddress(module, "ffxCreateContext"));
        api->destroy_context =
            reinterpret_cast<PfnFfxDestroyContext>(GetProcAddress(module, "ffxDestroyContext"));
        api->query = reinterpret_cast<PfnFfxQuery>(GetProcAddress(module, "ffxQuery"));
        api->dispatch = reinterpret_cast<PfnFfxDispatch>(GetProcAddress(module, "ffxDispatch"));
        if (!api->create_context || !api->destroy_context || !api->query || !api->dispatch) {
            LOG_WARNING(Render_Vulkan, "FSR 4: {} lacks the FFX API exports", PORT_LIBRARY);
            return nullptr;
        }
        LOG_INFO(Render_Vulkan, "FSR 4: loaded the fsr4-vk community Vulkan port, {}",
                 PORT_LIBRARY);
        return api;
    }();
    return port;
}

#else

bool IsSignedByAmd(const std::filesystem::path&) {
    return false;
}
'@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/vk_fsr4_upscaler.h'
$text = Read-Source $path
$text = Swap-Text $text @'
    MemoryAllocator& memory_allocator;
    std::shared_ptr<const FfxRuntime::Api> api;
'@ @'
    MemoryAllocator& memory_allocator;
    bool port; ///< fsr4-vk rather than AMD's runtime
    std::shared_ptr<const FfxRuntime::Api> api;
'@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/vk_fsr4_upscaler.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
#if defined(__linux__) && !defined(__ANDROID__)
/// The fsr4-vk model CheckFsr4Port picked for the device's enabled features. fsr4-vk would pick
/// by what the GPU supports, which can include features this device doesn't enable.
std::optional<Provider> FindFsr4(const FfxRuntime::Api& api, const Device& device) {
'@ @'
/// Whether FSR 4 runs through fsr4-vk here: always on Linux, on Windows with Intel's driver.
bool UsesPort([[maybe_unused]] const Device& device) {
#if defined(_WIN32)
    return device.GetDriverID() == VK_DRIVER_ID_INTEL_PROPRIETARY_WINDOWS;
#elif defined(__linux__) && !defined(__ANDROID__)
    return true;
#else
    return false;
#endif
}

/// The fsr4-vk model CheckFsr4Port picked for the device's enabled features. fsr4-vk would pick
/// by what the GPU supports, which can include features this device doesn't enable.
std::optional<Provider> FindFsr4Port(const FfxRuntime::Api& api, const Device& device) {
'@
$text = Swap-Text $text @'
    LOG_WARNING(Render_Vulkan, "FSR 4: fsr4-vk lacks its{} model; using FSR 3.1", suffix);
    return std::nullopt;
}
#else
/// The newest
'@ @'
    LOG_WARNING(Render_Vulkan, "FSR 4: fsr4-vk lacks its{} model; using FSR 3.1", suffix);
    return std::nullopt;
}

/// The newest
'@
$text = Swap-Text $text @'
             offered, fsr4 ? "" : " (no FSR 4; using FSR 3.1)");
    return fsr4;
}
#endif
} // Anonymous namespace
'@ @'
             offered, fsr4 ? "" : " (no FSR 4; using FSR 3.1)");
    return fsr4;
}
} // Anonymous namespace
'@
$text = Swap-Text $text @'
bool Fsr4Upscaler::IsWanted(const Device& device) {
#if defined(__linux__) && !defined(__ANDROID__)
    if (!Settings::values.amd_fsr4.GetValue()) {
        return false;
    }
    const VideoCommon::Fsr4PortSupport support =
'@ @'
bool Fsr4Upscaler::IsWanted(const Device& device) {
    if (!Settings::values.amd_fsr4.GetValue()) {
        return false;
    }
    if (!UsesPort(device)) {
        return device.GetDriverID() == VK_DRIVER_ID_AMD_PROPRIETARY;
    }
#ifdef _WIN32
    if (FfxRuntime::PortLibrary().empty()) {
        return false;
    }
#endif
    const VideoCommon::Fsr4PortSupport support =
'@
$text = Swap-Text $text @'
    return support.model.has_value();
#else
    return Settings::values.amd_fsr4.GetValue() &&
           device.GetDriverID() == VK_DRIVER_ID_AMD_PROPRIETARY;
#endif
}
'@ @'
    return support.model.has_value();
}
'@
$text = Swap-Text $text @'
      api{FfxRuntime::Acquire()} {
    const auto provider = api ? FindFsr4(*api, device) : std::nullopt;
'@ @'
      port{UsesPort(device_)}, api{port ? FfxRuntime::AcquirePort() : FfxRuntime::Acquire()} {
    const auto provider = !api   ? std::nullopt
                          : port ? FindFsr4Port(*api, device)
                                 : FindFsr4(*api, device);
'@
$text = Swap-Text $text @'
    ffxCreateBackendVKDesc backend{};
#if defined(__linux__)
    // The pinned
'@ @'
    ffxCreateBackendVKDesc backend{};
    // The pinned
'@
$text = Swap-Text $text @'
    backend.header.type = FFX_API_CREATE_CONTEXT_DESC_TYPE_BACKEND_VK_DEPRECATED;
#else
    backend.header.type = FFX_API_CREATE_CONTEXT_DESC_TYPE_BACKEND_VK;
#endif
'@ @'
    backend.header.type = port ? FFX_API_CREATE_CONTEXT_DESC_TYPE_BACKEND_VK_DEPRECATED
                               : FFX_API_CREATE_CONTEXT_DESC_TYPE_BACKEND_VK;
'@
$text = Swap-Text $text @'
#if defined(__linux__) && !defined(__ANDROID__)
    LOG_INFO(Render_Vulkan, "FSR 4: fsr4-vk {} context {}x{} -> {}x{}", provider_name,
             render_size.width, render_size.height, upscale_size.width, upscale_size.height);
#else
    LOG_INFO(Render_Vulkan, "FSR 4: AMD FSR {} context {}x{} -> {}x{}", provider_name,
             render_size.width, render_size.height, upscale_size.width, upscale_size.height);
#endif
'@ @'
    LOG_INFO(Render_Vulkan, "FSR 4: {} {} context {}x{} -> {}x{}", port ? "fsr4-vk" : "AMD FSR",
             provider_name, render_size.width, render_size.height, upscale_size.width,
             upscale_size.height);
'@
Save-Source $path $text

$path = 'video_core/vulkan_common/vulkan_device.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
#include "video_core/vulkan_common/vma.h"
'@ @'
#include "video_core/vulkan_common/ffx_files.h"
#include "video_core/vulkan_common/vma.h"
'@
$text = Swap-Text $text @'
#if defined(__linux__) && !defined(__ANDROID__)
    return WantsAmdFsr4(driver_id);
#else
    return false;
#endif
}
'@ @'
#if defined(__linux__) && !defined(__ANDROID__)
    return WantsAmdFsr4(driver_id);
#elif defined(_WIN32)
    // Intel graphics, only for the game it draws (Ocarina of Time) and with the port's library.
    return driver_id == VK_DRIVER_ID_INTEL_PROPRIETARY_WINDOWS &&
           Settings::values.amd_fsr4.GetValue() && Settings::values.ocarina_fsr.GetValue() &&
           !FfxRuntime::PortLibrary().empty();
#else
    return false;
#endif
}
'@
$text = Swap-Text $text @'
    if (host_float16_supported || (device_float16 && WantsAmdFsr4(driver_id))) {
'@ @'
    if (host_float16_supported ||
        (device_float16 && (WantsAmdFsr4(driver_id) || WantsFsr4Port(driver_id)))) {
'@
$text = Swap-Text $text @'
        .radv = properties.driver.driverID == VK_DRIVER_ID_MESA_RADV,
'@ @'
        .radv = properties.driver.driverID == VK_DRIVER_ID_MESA_RADV,
        .intel_windows = properties.driver.driverID == VK_DRIVER_ID_INTEL_PROPRIETARY_WINDOWS,
'@
# Only the FP8 network converts matrices, and it needs FP8 on the device.
$text = Swap-Text $text @'
        (!fsr4_port || !extensions.cooperative_matrix ||
'@ @'
        (!fsr4_port || !extensions.shader_float8 || !extensions.cooperative_matrix ||
'@
Save-Source $path $text

# The setting shows for Intel graphics too when the library is there. Its presence says nothing about their speed.
$path = 'qt_common/util/vk.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
#include "video_core/fsr4_support.h"
'@ @'
#include "video_core/fsr4_support.h"
#include "video_core/vulkan_common/ffx_files.h"
'@
$text = Swap-Text $text @'
#else
        const bool fsr4_capable = VideoCommon::IsFsr4CapableGpu(
            properties.properties.vendorID, driverID == VK_DRIVER_ID_AMD_PROPRIETARY, name);
#endif
'@ @'
#else
        bool fsr4_capable = VideoCommon::IsFsr4CapableGpu(
            properties.properties.vendorID, driverID == VK_DRIVER_ID_AMD_PROPRIETARY, name);
#ifdef _WIN32
        fsr4_capable = fsr4_capable || (driverID == VK_DRIVER_ID_INTEL_PROPRIETARY_WINDOWS &&
                                        !FfxRuntime::PortLibrary().empty());
#endif
#endif
'@
Save-Source $path $text

$path = 'lichii/spotlight/settings_page.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
    if (fsr4_capable || high.match(gpu_name).hasMatch()) {
'@ @'
    const bool fast_with_fsr4 = fsr4_capable && !gpu_name.contains(QStringLiteral("Intel"));
    if (fast_with_fsr4 || high.match(gpu_name).hasMatch()) {
'@
Save-Source $path $text

$path = 'lichii/configuration/amd_fsr4_panel.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
            .arg(version, PathText(FfxRuntime::Folder()));
'@ @'
            .arg(version, PathText(FfxRuntime::Folder())) +
        (FfxRuntime::PortLibrary().empty()
             ? QString{}
             : QString{QStringLiteral("\n") + Tr("Intel graphics use fsr4-vk instead, the community Vulkan "
                                         "port of FSR 4 that came with this build.")});
'@
Save-Source $path $text

$path = 'lichii/configuration/configure_per_game.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
                          tr("XeSS on Intel graphics, FSR 4 on supported AMD graphics, "
                             "otherwise FSR 3.1")),
'@ @'
                          tr("FSR 4 on supported AMD and Intel graphics, XeSS on Intel graphics "
                             "without it, otherwise FSR 3.1")),
'@
Save-Source $path $text

$path = 'qt_common/config/shared_translation.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
              "Works on any supported Vulkan GPU.\nIntel graphics on Windows: Intel XeSS, when "
              "Intel's libxess.dll is in the user folder's xess folder. AMD graphics: FSR 4, when "
              "it is turned on and can run. Otherwise: FSR 3.1.\nNVIDIA DLSS takes precedence when "
'@ @'
              "Works on any supported Vulkan GPU.\nAMD graphics, and Intel graphics on Windows: "
              "FSR 4, when it is turned on and can run. Intel graphics without it: Intel XeSS, when "
              "Intel's libxess.dll is in the user folder's xess folder. "
              "Otherwise: FSR 3.1.\nNVIDIA DLSS takes precedence when "
'@
Save-Source $path $text

# ---- 6. the grass keeps the camera's motion: with a motion for each blade it flickered over a wider area (XeSS, Arc 140V)
$path = 'video_core/ocarina_turf.h'
$text = Read-Source $path
$text = Swap-Text $text @'
/// EDEN_OOT_TURF: "off" leaves the grass out, "on" also covers FSR 4, "show" gives every pixel
/// drawn one fixed motion, and a number is the distance the blades are covered to.
struct OcarinaTurfSwitch {
    bool off{};
'@ @'
/// EDEN_OOT_TURF: without it the grass is left out. "on" gives each blade its motion, also with
/// FSR 4, "show" gives every pixel drawn one fixed motion, and a number is the distance the blades
/// are covered to.
struct OcarinaTurfSwitch {
    bool off{true};
'@
$text = Swap-Text $text @'
        result.off = text == "off" || text == "0";
'@ @'
        result.off = text.empty() || text == "off" || text == "0";
'@
Save-Source $path $text
# ---- 7. the bar under the game names the FSR 4 in use: "FSR 4.1.2" for AMD's own, "FSR 4.1.1-vk" for fsr4-vk
$path = 'video_core/ocarina_upscaler_status.h'
$text = Read-Source $path
$text = Swap-Text $text @'
inline std::atomic<u64> ocarina_upscaler_frames{0}; ///< Frames drawn by any of them.
'@ @'
inline std::atomic<u64> ocarina_upscaler_frames{0}; ///< Frames drawn by any of them.

/// The FSR 4 that runs: major, minor and patch in a byte each, and FSR4_PORT for fsr4-vk. 0 for
/// one whose name has no version.
inline constexpr u32 FSR4_PORT = 1U << 24;
inline std::atomic<u32> ocarina_fsr4_version{0};
'@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/vk_fsr4_upscaler.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
#include "common/settings.h"
'@ @'
#include "common/settings.h"
#include "video_core/ocarina_upscaler_status.h"
'@
$text = Swap-Text $text @'
/// Whether FSR 4 runs through fsr4-vk here
'@ @'
/// "4.1.2" or "4.1.1 Vulkan INT8" as VideoCore::ocarina_fsr4_version has it, or 0.
u32 PackedVersion(std::string_view name) {
    std::array<u32, 3> parts{};
    size_t part = 0;
    bool digits = false;
    for (const char c : name) {
        if (c >= '0' && c <= '9') {
            parts[part] = parts[part] * 10 + static_cast<u32>(c - '0');
            digits = true;
            if (parts[part] > 255) {
                return 0;
            }
        } else if (c == '.' && digits && part + 1 < parts.size()) {
            ++part;
            digits = false;
        } else {
            break;
        }
    }
    return digits && part == 2 ? (parts[0] << 16) | (parts[1] << 8) | parts[2] : 0;
}

/// Whether FSR 4 runs through fsr4-vk here
'@
$text = Swap-Text $text @'
#include <cstddef>
#include <optional>
#include <string>
#include <vector>
'@ @'
#include <array>
#include <cstddef>
#include <optional>
#include <string>
#include <string_view>
#include <vector>
'@
$text = Swap-Text $text @'
    render_extent = render_size;
    upscale_extent = upscale_size;
'@ @'
    render_extent = render_size;
    upscale_extent = upscale_size;
    const u32 version = PackedVersion(provider_name);
    VideoCore::ocarina_fsr4_version.store(
        version != 0 && port ? version | VideoCore::FSR4_PORT : version, std::memory_order_relaxed);
'@
Save-Source $path $text

$path = 'lichii/main_window.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
        case VideoCore::OcarinaUpscaler::Fsr4:
            upscaler_text = QStringLiteral("FSR 4");
            break;
'@ @'
        case VideoCore::OcarinaUpscaler::Fsr4: {
            const u32 version = VideoCore::ocarina_fsr4_version.load(std::memory_order_relaxed);
            upscaler_text = QStringLiteral("FSR 4");
            if (version != 0) {
                upscaler_text = QStringLiteral("FSR %1.%2.%3")
                                    .arg((version >> 16) & 0xFF)
                                    .arg((version >> 8) & 0xFF)
                                    .arg(version & 0xFF);
                if ((version & VideoCore::FSR4_PORT) != 0) {
                    upscaler_text += QStringLiteral("-vk");
                }
            }
            break;
        }
'@
Save-Source $path $text
'Ocarina: FSR 4 on Intel graphics through fsr4-vk, its version in the bar, no motion for single grass blades'

# ---- 7. Test switches for the grass on Intel's built-in graphics (EDEN_NX2_ARC_TEST, nothing changes without it)
$path = 'video_core/arc_test.h'
$text = @'
// SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
// SPDX-License-Identifier: GPL-3.0-or-later

// Ocarina of Time's grass changes more from frame to frame on Intel's built-in graphics than on an
// AMD card, with every upscaler and with none. EDEN_NX2_ARC_TEST holds names separated by commas;
// each gives the Intel driver what the AMD driver gets in one place, to find the place that matters:
//   d32       24-bit depth is stored as a float and shader-written depth is rounded, as on AMD
//   barriers  barriers inside conditional rendering, which Intel's drivers are kept from
//   nomatrix  the game's network runs in shader emulation, not on 8x16x16 cooperative matrices

#pragma once

#include <algorithm>
#include <cstddef>
#include <cstdlib>
#include <string_view>

namespace VideoCommon {

[[nodiscard]] inline bool ArcTest(std::string_view name) {
    static const std::string_view chosen = [] {
        const char* const value = std::getenv("EDEN_NX2_ARC_TEST");
        return value != nullptr ? std::string_view{value} : std::string_view{};
    }();
    std::size_t at = 0;
    while (at < chosen.size()) {
        const std::size_t end = (std::min)(chosen.find(',', at), chosen.size());
        if (chosen.substr(at, end - at) == name) {
            return true;
        }
        at = end + 1;
    }
    return false;
}

} // namespace VideoCommon
'@
Save-Source $path $text

$path = 'video_core/vulkan_common/vulkan_device.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
#include "video_core/vulkan_common/vulkan_device.h"
'@ @'
#include "video_core/arc_test.h"
#include "video_core/vulkan_common/vulkan_device.h"
'@
$text = Swap-Text $text @'
    if (driver_id == VK_DRIVER_ID_AMD_PROPRIETARY) {
        // AMD hardware has no 24-bit depth (GPUOpen AMD-Gfx-Drivers#64). The D24 formats this
'@ @'
    if (driver_id == VK_DRIVER_ID_AMD_PROPRIETARY || VideoCommon::ArcTest("d32")) {
        // AMD hardware has no 24-bit depth (GPUOpen AMD-Gfx-Drivers#64). The D24 formats this
'@
$text = Swap-Text $text @'
    supports_conditional_barriers =
        !is_intel_windows && driver_id != VK_DRIVER_ID_INTEL_OPEN_SOURCE_MESA;
'@ @'
    supports_conditional_barriers =
        (!is_intel_windows && driver_id != VK_DRIVER_ID_INTEL_OPEN_SOURCE_MESA) ||
        VideoCommon::ArcTest("barriers");
    if (const char* const arc_test = std::getenv("EDEN_NX2_ARC_TEST")) {
        LOG_WARNING(Render_Vulkan, "EDEN_NX2_ARC_TEST: {}", arc_test);
    }
'@
$text = Swap-Text $text @'
            usable && has_shape(8, 16) && IsGuestWarpSizeSupported(VK_SHADER_STAGE_COMPUTE_BIT);
'@ @'
            usable && has_shape(8, 16) && IsGuestWarpSizeSupported(VK_SHADER_STAGE_COMPUTE_BIT) &&
            !VideoCommon::ArcTest("nomatrix");
'@
Save-Source $path $text
'Ocarina: test switches for the grass on Intel graphics (EDEN_NX2_ARC_TEST)'

# ---- 8. More test switches for the grass on Intel's built-in graphics (EDEN_NX2_ARC_TEST, nothing changes without it):
#   width32  every mesh, task and compute stage asks for the guest's 32-wide subgroup, not only the ones that use warp operations
#            (Intel may pick 16 otherwise; the first start with it can compile for minutes)
#   demote   conditional discards are gathered at the end of the fragment shader, as on AMD's drivers
#   shuffle  fragment shuffles go through the broadcast loop, as on AMD's driver
$path = 'video_core/renderer_vulkan/vk_graphics_pipeline.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
#include "video_core/renderer_vulkan/vk_graphics_pipeline.h"
'@ @'
#include "video_core/arc_test.h"
#include "video_core/renderer_vulkan/vk_graphics_pipeline.h"
'@
$text = Swap-Text $text @'
                                   info.uses_subgroup_shuffles || info.uses_subgroup_mask;
        const bool force_warp_size = !emulated_vertex && uses_warp_ops && device.IsExtSubgroupSizeControlSupported() &&
'@ @'
                                   info.uses_subgroup_shuffles || info.uses_subgroup_mask ||
                                   VideoCommon::ArcTest("width32");
        const bool force_warp_size = !emulated_vertex && uses_warp_ops && device.IsExtSubgroupSizeControlSupported() &&
'@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/vk_compute_pipeline.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
#include "video_core/renderer_vulkan/vk_compute_pipeline.h"
'@ @'
#include "video_core/arc_test.h"
#include "video_core/renderer_vulkan/vk_compute_pipeline.h"
'@
$text = Swap-Text $text @'
                                   info.uses_quad_shuffles || info.uses_fswzadd ||
                                   uses_cooperative_matrix;
'@ @'
                                   info.uses_quad_shuffles || info.uses_fswzadd ||
                                   uses_cooperative_matrix || VideoCommon::ArcTest("width32");
'@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/vk_pipeline_cache.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
#include "video_core/renderer_vulkan/vk_pipeline_cache.h"
'@ @'
#include "video_core/arc_test.h"
#include "video_core/renderer_vulkan/vk_pipeline_cache.h"
'@
$text = Swap-Text $text @'
        .has_broken_spirv_fragment_shuffle = driver_id == VK_DRIVER_ID_AMD_PROPRIETARY,
'@ @'
        .has_broken_spirv_fragment_shuffle = driver_id == VK_DRIVER_ID_AMD_PROPRIETARY ||
                                             VideoCommon::ArcTest("shuffle"),
'@
$text = Swap-Text $text @'
                                driver_id == VK_DRIVER_ID_SAMSUNG_PROPRIETARY,
        .support_snorm_render_buffer = true,
'@ @'
                                driver_id == VK_DRIVER_ID_SAMSUNG_PROPRIETARY ||
                                VideoCommon::ArcTest("demote"),
        .support_snorm_render_buffer = true,
'@
Save-Source $path $text

# Frame dump: EDEN_NX2_FRAME_DUMP_FRAMES=<n> also captures the frames right after the first, each into its own folder
# (<dir>_2, <dir>_3 ...), to compare one frame with the next on each graphics card.
$path = 'video_core/renderer_vulkan/vk_frame_dump.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
                 .summary = true,
                 .truncated = truncated});
        return;
'@ @'
                 .summary = true,
                 .truncated = truncated});
        {
            // EDEN_NX2_FRAME_DUMP_FRAMES: the frames right after the first go into <dir>_2, <dir>_3 ...
            static u32 dump_more = [] {
                const char* const env_frames = std::getenv("EDEN_NX2_FRAME_DUMP_FRAMES");
                const unsigned long wanted = env_frames ? std::strtoul(env_frames, nullptr, 10) : 1UL;
                return static_cast<u32>(wanted > 1UL ? (wanted < 8UL ? wanted : 8UL) - 1UL : 0UL);
            }();
            static u32 dump_taken = 1;
            static const std::filesystem::path dump_first = directory;
            if (dump_more == 0 || schedule.CaptureId() != 0) {
                return;
            }
            --dump_more;
            ++dump_taken;
            std::filesystem::path dump_next = dump_first;
            dump_next += fmt::format("_{}", dump_taken);
            Arm({.id = 0,
                 .directory = std::move(dump_next),
                 .sampled = schedule.Sampled(),
                 .buffers = schedule.Buffers(),
                 .shaders = schedule.Shaders(),
                 .raw = write_raw,
                 .size_cap = size_cap,
                 .preview_max = preview_max,
                 .preview_jpeg = preview_jpeg});
            if (schedule.Tick(elapsed) != FrameDumpSchedule::Step::Start) {
                return;
            }
        }
        break;
'@
Save-Source $path $text

# Ocarina of Time, after the first plays of the third v7 (2026-12-31). Runs on the source of build-650 after the
# steps of nnk-build.yml, which fetches this file from beside itself.
# 1. FSR 4 on AMD's driver draws the scene without the sub-pixel shake: with it the hat and the sword flickered by day.
# 2. The picture beside the item page of the pause menu is not dropped by the texture cache's collector (#2056).
# 3. The grass motion takes only the programs that read the pool alone, with three corners or six for four triangles.
# 4. The motion of every skinned mesh drawn like Link's body, not of the body alone.
# 5. FSR 4 on Intel graphics through fsr4-vk. 6. No motion for single grass blades.
# 7. Test switches for the grass on Intel's built-in graphics (EDEN_NX2_ARC_TEST).
# 8. More of those switches (width32, demote, shuffle) and a frame dump of frames in a row.
# 9. Test switches for XeSS in Ocarina (xnojitter, xjitterhalf, xmask, xhdr, xskin, xdepth).
# 10. XeSS in Ocarina without the sub-pixel offsets and with the other skinned meshes' motion (tests: xjitter, xnoskin).
# 11. FlyHigh gives way to optical flow: at the first miss on an integrated GPU, after four within a minute elsewhere.
# 12. A game's add-ons page shows updates and DLC first and the mods below; the chips jump to their part.
# 13. Optical flow searches motion only for frames that get generated frames.
# 14. One copy of the program at a time from one folder, of whichever version.
# 15. The library: a file can be marked as a Switch 2 game; folders on exFAT and FAT are listed again at every start.
# 16. The lobby: a right-click on the selected game's name copies the whole name.
# 17. The lobby: a left click on the name offers the copy too.
# 18. Tools that fetch, check and apply upstream commits. Then upstream changes after build-861:
# 19. Upstream shader fixes: #4331, #4370, #4389, #4390, #4399.
# 20. Upstream library and install fixes: #4350, #4412, #4392, #4349, #4402, and two guards round a NAND install.
# 21. Upstream file system fixes: #4410, #4404, #4364, #4446, #4336.
# 22. Upstream graphics and memory fixes: #4422, #4413, #4385.
# 23. Upstream CPU translator: #4439, #4440 and the floating-point fast paths of #4435.
# 24. Upstream #4435 in parts: thread wake-ups, timing, macro state reuse.
# 25. The library search also looks through the user's own search names.
# 26. A save state pairs the GPU channels by their order, so a state also loads at a title screen that makes them again.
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

# ---- 9. Test switches for Intel XeSS in Ocarina of Time (EDEN_NX2_ARC_TEST, nothing changes without it). With XeSS the lit
#      hat, sword and bunny hood flicker by day and the hood's ears leave trails; FSR 4 on AMD's driver shows neither.
#   xnojitter    the scene is drawn without the sub-pixel offsets and XeSS is told none, as FSR 4 has it since section 1
#   xjitterhalf  the offsets reach half as far, about the middle of their range (XeSS is told the offsets that were drawn)
#   xmask        XeSS takes the mask of glows and particles that FSR takes as its reactive mask (responsive pixel mask)
#   xhdr         XeSS is not told that the colour is tonemapped, and applies its own tonemapping
#   xskin        the skinned meshes of other vertex layouts than Link's get their own motion too (only the ones with
#                Link's 48-byte layout have it); the replay's depth comparison leaves out what does not fit
#   xdepth       that depth comparison is sixteen times as wide (256 steps of a float, not 16)
# xskin and xdepth are in the motion that FSR takes too: they act with every upscaler when the variable names them.
$path = 'video_core/renderer_vulkan/vk_xess_upscaler.h'
$text = Read-Source $path
$text = Swap-Text $text @'
        std::array<f32, 2> jitter; ///< Offset the scene was drawn with, in render pixels.
        bool reset;
    };
'@ @'
        std::array<f32, 2> jitter; ///< Offset the scene was drawn with, in render pixels.
        bool reset;
        /// For tests (EDEN_NX2_ARC_TEST=xmask): the mask FSR takes as its reactive mask, or none.
        Image mask{};
    };
'@
$text = Swap-Text $text @'
    [[nodiscard]] bool Fits(VkExtent2D render_size, VkExtent2D upscale_size) const noexcept;
'@ @'
    [[nodiscard]] bool Fits(VkExtent2D render_size, VkExtent2D upscale_size) const noexcept;
    /// For tests (xmask): a mask without marks, for the frames that have none of their own.
    [[nodiscard]] Image EmptyMask(VkExtent2D mask_size);
'@
$text = Swap-Text $text @'
    vk::ImageView output_view;
    std::atomic_bool failed{};
'@ @'
    vk::ImageView output_view;
    vk::Image empty_mask; ///< For tests (xmask), as large as the scene.
    vk::ImageView empty_mask_view;
    VkExtent2D empty_mask_size{};
    std::atomic_bool failed{};
'@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/vk_xess_upscaler.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
#include "video_core/renderer_vulkan/vk_xess_upscaler.h"
'@ @'
#include "video_core/arc_test.h"
#include "video_core/renderer_vulkan/vk_xess_upscaler.h"
'@
$text = Swap-Text $text @'
constexpr u32 XESS_FLAGS = XESS_INIT_FLAG_LDR_INPUT_COLOR;
'@ @'
constexpr u32 XESS_FLAGS = XESS_INIT_FLAG_LDR_INPUT_COLOR;
constexpr VkFormat XESS_MASK_FORMAT = VK_FORMAT_R16_SFLOAT;

/// For tests (EDEN_NX2_ARC_TEST): "xmask" gives XeSS the mask of glows and particles that FSR takes
/// as its reactive mask, "xhdr" leaves the colour's range to XeSS's own tonemapping.
u32 XessFlags() {
    static const u32 test_flags = [] {
        u32 chosen_flags = XESS_FLAGS;
        if (VideoCommon::ArcTest("xmask")) {
            chosen_flags |= static_cast<u32>(XESS_INIT_FLAG_RESPONSIVE_PIXEL_MASK);
        }
        if (VideoCommon::ArcTest("xhdr")) {
            chosen_flags &= ~static_cast<u32>(XESS_INIT_FLAG_LDR_INPUT_COLOR);
        }
        if (chosen_flags != XESS_FLAGS) {
            LOG_INFO(Render_Vulkan, "XeSS: test flags {:#x} in place of {:#x}", chosen_flags,
                     XESS_FLAGS);
        }
        return chosen_flags;
    }();
    return test_flags;
}
'@
$text = Swap-Text $text @'
        return choice == "center" || choice == "off" ? 0.0f : 0.5f;
'@ @'
        // For tests (EDEN_NX2_ARC_TEST=xnojitter): no offsets are drawn, so nothing is taken off.
        const bool unshifted =
            choice == "center" || choice == "off" || VideoCommon::ArcTest("xnojitter");
        return unshifted ? 0.0f : 0.5f;
'@
$text = Swap-Text $text @'
    params.initFlags = XESS_FLAGS;
'@ @'
    params.initFlags = XessFlags();
'@
$text = Swap-Text $text @'
bool XessUpscaler::Upscale(const Inputs& inputs) {
    if (failed.load()) {
'@ @'
/// For tests (EDEN_NX2_ARC_TEST=xmask): a mask without marks for the frames that have none of
/// their own, as large as the scene.
XessUpscaler::Image XessUpscaler::EmptyMask(VkExtent2D mask_size) {
    if (!empty_mask || empty_mask_size.width != mask_size.width ||
        empty_mask_size.height != mask_size.height) {
        if (empty_mask) {
            scheduler.Finish(); // the old one may still be in use
        }
        empty_mask_view = {};
        empty_mask = memory_allocator.CreateImage(VkImageCreateInfo{
            .sType = VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
            .pNext = nullptr,
            .flags = 0,
            .imageType = VK_IMAGE_TYPE_2D,
            .format = XESS_MASK_FORMAT,
            .extent = {mask_size.width, mask_size.height, 1},
            .mipLevels = 1,
            .arrayLayers = 1,
            .samples = VK_SAMPLE_COUNT_1_BIT,
            .tiling = VK_IMAGE_TILING_OPTIMAL,
            .usage = VK_IMAGE_USAGE_SAMPLED_BIT | VK_IMAGE_USAGE_TRANSFER_DST_BIT,
            .sharingMode = VK_SHARING_MODE_EXCLUSIVE,
            .queueFamilyIndexCount = 0,
            .pQueueFamilyIndices = nullptr,
            .initialLayout = VK_IMAGE_LAYOUT_UNDEFINED,
        });
        empty_mask_view = device.GetLogical().CreateImageView(VkImageViewCreateInfo{
            .sType = VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
            .pNext = nullptr,
            .flags = 0,
            .image = *empty_mask,
            .viewType = VK_IMAGE_VIEW_TYPE_2D,
            .format = XESS_MASK_FORMAT,
            .components{},
            .subresourceRange = XESS_OUTPUT_RANGE,
        });
        empty_mask_size = mask_size;
        scheduler.RequestOutsideRenderPassOperationContext();
        scheduler.Record([image = *empty_mask](vk::CommandBuffer cmdbuf) {
            cmdbuf.PipelineBarrier(VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT,
                                   VK_PIPELINE_STAGE_TRANSFER_BIT, 0,
                                   XessBarrier(image, XESS_OUTPUT_RANGE, 0,
                                               VK_ACCESS_TRANSFER_WRITE_BIT,
                                               VK_IMAGE_LAYOUT_UNDEFINED,
                                               VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL));
            const VkClearColorValue no_marks{};
            cmdbuf.ClearColorImage(image, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, no_marks,
                                   XESS_OUTPUT_RANGE);
            cmdbuf.PipelineBarrier(VK_PIPELINE_STAGE_TRANSFER_BIT,
                                   VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, 0,
                                   XessBarrier(image, XESS_OUTPUT_RANGE,
                                               VK_ACCESS_TRANSFER_WRITE_BIT,
                                               VK_ACCESS_SHADER_READ_BIT,
                                               VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
                                               VK_IMAGE_LAYOUT_GENERAL));
        });
    }
    return Image{*empty_mask, *empty_mask_view, XESS_MASK_FORMAT, XESS_OUTPUT_RANGE,
                 empty_mask_size};
}

bool XessUpscaler::Upscale(const Inputs& inputs) {
    if (failed.load()) {
'@
$text = Swap-Text $text @'
                       inputs.upscale_size};
    scheduler.RequestOutsideRenderPassOperationContext();
    scheduler.Record([this, inputs, output, started](vk::CommandBuffer cmdbuf) {
'@ @'
                       inputs.upscale_size};
    // For tests (EDEN_NX2_ARC_TEST=xmask): the frame's mask, or the empty one where it has none.
    Image masking{};
    if ((XessFlags() & static_cast<u32>(XESS_INIT_FLAG_RESPONSIVE_PIXEL_MASK)) != 0) {
        masking = inputs.mask.image != VK_NULL_HANDLE ? inputs.mask : EmptyMask(inputs.render_size);
    }
    scheduler.RequestOutsideRenderPassOperationContext();
    scheduler.Record([this, inputs, output, started, masking](vk::CommandBuffer cmdbuf) {
'@
$text = Swap-Text $text @'
                               VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, 0, {}, {}, to_read);

        xess_vk_execute_params_t params{};
'@ @'
                               VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, 0, {}, {}, to_read);
        const bool masked = masking.image != VK_NULL_HANDLE;
        if (masked) {
            cmdbuf.PipelineBarrier(VK_PIPELINE_STAGE_ALL_COMMANDS_BIT,
                                   VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, 0,
                                   XessBarrier(masking.image, masking.range, WRITES,
                                               VK_ACCESS_SHADER_READ_BIT, VK_IMAGE_LAYOUT_GENERAL,
                                               VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL));
        }

        xess_vk_execute_params_t params{};
'@
$text = Swap-Text $text @'
        params.outputTexture = XessImage(output);
'@ @'
        params.outputTexture = XessImage(output);
        if (masked) {
            params.responsivePixelMaskTexture = XessImage(masking);
        }
'@
$text = Swap-Text $text @'
        cmdbuf.PipelineBarrier(VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT,
                               VK_PIPELINE_STAGE_ALL_COMMANDS_BIT, 0, {}, {}, back);
'@ @'
        cmdbuf.PipelineBarrier(VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT,
                               VK_PIPELINE_STAGE_ALL_COMMANDS_BIT, 0, {}, {}, back);
        if (masked) {
            cmdbuf.PipelineBarrier(VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT,
                                   VK_PIPELINE_STAGE_ALL_COMMANDS_BIT, 0,
                                   XessBarrier(masking.image, masking.range,
                                               VK_ACCESS_SHADER_READ_BIT, 0,
                                               VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,
                                               VK_IMAGE_LAYOUT_GENERAL));
        }
'@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/vk_ocarina_camera_motion.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
#include "video_core/renderer_vulkan/vk_ocarina_camera_motion.h"
'@ @'
#include "video_core/arc_test.h"
#include "video_core/renderer_vulkan/vk_ocarina_camera_motion.h"
'@
$text = Swap-Text $text @'
        constexpr u32 depth_tolerance = 16;
        cmd.PushConstants(*shared.layout, VK_SHADER_STAGE_FRAGMENT_BIT, depth_tolerance);
'@ @'
        // For tests (EDEN_NX2_ARC_TEST=xdepth): sixteen times as wide.
        static const u32 depth_tolerance = VideoCommon::ArcTest("xdepth") ? 256U : 16U;
        cmd.PushConstants(*shared.layout, VK_SHADER_STAGE_FRAGMENT_BIT, depth_tolerance);
'@
$text = Swap-Text $text @'
            .jitter = jitter,
            .reset = xess_reset,
        });
'@ @'
            .jitter = jitter,
            .reset = xess_reset,
            // For tests (EDEN_NX2_ARC_TEST=xmask): the mask FSR takes. XeSS leaves it otherwise.
            .mask = bias_image ? XessUpscaler::Image{bias_image, bias_view, BIAS_FORMAT,
                                                     COLOR_RANGE, extent}
                               : XessUpscaler::Image{},
        });
'@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/vk_rasterizer.h'
$text = Read-Source $path
$text = Swap-Text $text @'
        std::array<f32, 280 * 12> bones{};

        /// Another pass over the same mesh in the same frame (depth, shadow, colour).
'@ @'
        std::array<f32, 280 * 12> bones{};
        /// For tests (EDEN_NX2_ARC_TEST=xskin): a vertex layout other than Link's. Where its
        /// weights (two inputs) and its joints (two inputs) lie in a vertex: the first byte, the
        /// number of parts and the bytes of a part. No parts in the joints: Link's own layout.
        struct SkinInput {
            u32 offset{};
            u32 parts{};
            u32 bytes{};
        };
        u32 skin_stride{48};
        std::array<SkinInput, 4> skin{};

        /// Another pass over the same mesh in the same frame (depth, shadow, colour).
'@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/vk_rasterizer.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
#include "video_core/renderer_vulkan/vk_rasterizer.h"
'@ @'
#include "video_core/arc_test.h"
#include "video_core/renderer_vulkan/vk_rasterizer.h"
'@
$text = Swap-Text $text @'
    return draw.topology == Maxwell::PrimitiveTopology::Triangles &&
           draw.index_buffer.count >= 36 && draw.index_buffer.count <= 60000 &&
           draw.index_buffer.count % 3 == 0 && draw.index_buffer.FormatSizeInBytes() == 2 &&
           stream.IsEnabled() && stream.stride == 48 && regs.zeta_enable != 0 && width >= 640 &&
           width * 3 >= height * 4;
'@ @'
    // For tests (EDEN_NX2_ARC_TEST=xskin): the vertices of other sizes too.
    static const bool other_skins = VideoCommon::ArcTest("xskin");
    const u32 vertex_bytes = static_cast<u32>(stream.stride);
    return draw.topology == Maxwell::PrimitiveTopology::Triangles &&
           draw.index_buffer.count >= 36 && draw.index_buffer.count <= 60000 &&
           draw.index_buffer.count % 3 == 0 && draw.index_buffer.FormatSizeInBytes() == 2 &&
           stream.IsEnabled() &&
           (vertex_bytes == 48 || (other_skins && vertex_bytes >= 24 && vertex_bytes <= 56)) &&
           regs.zeta_enable != 0 && width >= 640 && width * 3 >= height * 4;
'@
$text = Swap-Text $text @'
    if (!attribute(0, VK_FORMAT_R32G32B32_SFLOAT, 0) ||
        !attribute(4, VK_FORMAT_R8G8B8A8_UNORM, 40) || !attribute(5, VK_FORMAT_R8G8B8A8_UNORM, 44) ||
        !attribute(6, VK_FORMAT_R16G16B16A16_UINT, 12) || !attribute(7, VK_FORMAT_R16G16B16A16_UINT, 20)) {
        return std::nullopt;
    }

    OcarinaActorPose pose{
        .channel = gpu_memory,
        .vertex = stream.Address(),
        .indices = draw.index_buffer.IndexStart(),
        .base_vertex = static_cast<s32>(draw.base_index),
        .index_count = draw.index_buffer.count,
    };
'@ @'
    const u32 vertex_bytes = static_cast<u32>(stream.stride);
    const bool links_layout =
        vertex_bytes == 48 && attribute(0, VK_FORMAT_R32G32B32_SFLOAT, 0) &&
        attribute(4, VK_FORMAT_R8G8B8A8_UNORM, 40) && attribute(5, VK_FORMAT_R8G8B8A8_UNORM, 44) &&
        attribute(6, VK_FORMAT_R16G16B16A16_UINT, 12) && attribute(7, VK_FORMAT_R16G16B16A16_UINT, 20);
    // For tests (EDEN_NX2_ARC_TEST=xskin): the skinned meshes of other vertex layouts are taken
    // too. Where their weights (inputs 4 and 5, bytes) and their joints (inputs 6 and 7, bytes
    // or words) lie is noted here, and ReadOcarinaActor brings them into Link's layout.
    static const bool other_skins = VideoCommon::ArcTest("xskin");
    std::array<OcarinaActorPose::SkinInput, 4> skin_inputs{};
    if (!links_layout) {
        if (!other_skins || !attribute(0, VK_FORMAT_R32G32B32_SFLOAT, 0)) {
            return std::nullopt;
        }
        for (u32 skin_slot = 0; skin_slot < 4; ++skin_slot) {
            const auto& skin_attrib = regs.vertex_attrib_format[4 + skin_slot];
            if (skin_attrib.constant != 0) {
                continue; // the layout has no such input
            }
            const VkFormat skin_format =
                MaxwellToVK::VertexFormat(device, skin_attrib.type, skin_attrib.size);
            const bool words = skin_format == VK_FORMAT_R16_UINT ||
                               skin_format == VK_FORMAT_R16G16_UINT ||
                               skin_format == VK_FORMAT_R16G16B16A16_UINT;
            u32 parts = 0;
            if (skin_slot < 2) {
                parts = skin_format == VK_FORMAT_R8_UNORM         ? 1U
                        : skin_format == VK_FORMAT_R8G8_UNORM     ? 2U
                        : skin_format == VK_FORMAT_R8G8B8A8_UNORM ? 4U
                                                                  : 0U;
            } else if (skin_format == VK_FORMAT_R8_UINT || skin_format == VK_FORMAT_R16_UINT) {
                parts = 1;
            } else if (skin_format == VK_FORMAT_R8G8_UINT ||
                       skin_format == VK_FORMAT_R16G16_UINT) {
                parts = 2;
            } else if (skin_format == VK_FORMAT_R8G8B8A8_UINT ||
                       skin_format == VK_FORMAT_R16G16B16A16_UINT) {
                parts = 4;
            }
            const u32 part_bytes = words ? 2U : 1U;
            const u32 skin_offset = static_cast<u32>(skin_attrib.offset);
            if (parts == 0 || skin_attrib.buffer != 0 ||
                skin_offset + parts * part_bytes > vertex_bytes) {
                return std::nullopt;
            }
            skin_inputs[skin_slot] = {skin_offset, parts, part_bytes};
        }
        // Each joint has its weight, or one joint alone carries the vertex.
        const bool paired = skin_inputs[0].parts == skin_inputs[2].parts &&
                            skin_inputs[1].parts == skin_inputs[3].parts;
        const bool one_joint = skin_inputs[0].parts == 0 && skin_inputs[1].parts == 0 &&
                               skin_inputs[2].parts == 1 && skin_inputs[3].parts == 0;
        if (skin_inputs[2].parts == 0 || (!paired && !one_joint)) {
            return std::nullopt;
        }
    }

    OcarinaActorPose pose{
        .channel = gpu_memory,
        .vertex = stream.Address(),
        .indices = draw.index_buffer.IndexStart(),
        .base_vertex = static_cast<s32>(draw.base_index),
        .index_count = draw.index_buffer.count,
    };
    pose.skin_stride = vertex_bytes;
    pose.skin = skin_inputs;
'@
$text = Swap-Text $text @'
        if (stage != 0 || storage || (index != 4 && index != 6) ||
'@ @'
        if (stage != 0 || storage ||
            (index != 4 && index != 6 && !(other_skins && index == 7)) ||
'@
$text = Swap-Text $text @'
            device_memory.ReadBlockUnsafe(binding.device_addr, pose.bones.data(), sizeof(pose.bones));
            bones_found = true;
        }
    });
'@ @'
            device_memory.ReadBlockUnsafe(binding.device_addr, pose.bones.data(), sizeof(pose.bones));
            bones_found = true;
        }
        // For tests (xskin): some programs keep the bones one bank further (the survey in the log).
        if (index == 7 && size == 13568 && !bones_found) {
            device_memory.ReadBlockUnsafe(binding.device_addr, pose.bones.data(), sizeof(pose.bones));
            bones_found = true;
        }
    });
'@
$text = Swap-Text $text @'
    constexpr size_t stride = 48;
    std::vector<u16> indices(now.index_count);
'@ @'
    // 48 bytes, but for the tests of other vertex layouts (EDEN_NX2_ARC_TEST=xskin).
    const size_t stride = now.skin_stride;
    if (before.skin_stride != now.skin_stride) {
        return false;
    }
    std::vector<u16> indices(now.index_count);
'@
$text = Swap-Text $text @'
    for (u16& index : indices) {
        index -= minimum;
    }

    mesh = {std::move(vertices), std::move(indices), now.origin, before.origin, now.bones, before.bones};
'@ @'
    for (u16& index : indices) {
        index -= minimum;
    }
    if (now.skin[2].parts != 0) {
        // For tests (EDEN_NX2_ARC_TEST=xskin): another layout, brought into the 48 bytes of
        // Link's for the replay: the place at 0, the joints at 12 and 20 (words), the weights
        // at 40 and 44 (bytes).
        std::vector<u8> relaid(size_t{vertex_count} * 48);
        for (size_t vertex_at = 0; vertex_at < vertex_count; ++vertex_at) {
            const u8* const skin_from = vertices.data() + vertex_at * stride;
            u8* const skin_to = relaid.data() + vertex_at * 48;
            for (size_t place_byte = 0; place_byte < 12; ++place_byte) {
                skin_to[place_byte] = skin_from[place_byte];
            }
            for (size_t skin_half = 0; skin_half < 2; ++skin_half) {
                const auto& weights_in = now.skin[skin_half];
                const auto& joints_in = now.skin[2 + skin_half];
                for (size_t joint_at = 0; joint_at < joints_in.parts; ++joint_at) {
                    const u8* const joint_from =
                        skin_from + joints_in.offset + joint_at * joints_in.bytes;
                    u8* const joint_to = skin_to + 12 + skin_half * 8 + joint_at * 2;
                    joint_to[0] = joint_from[0];
                    joint_to[1] = joints_in.bytes == 2 ? joint_from[1] : u8{0};
                }
                for (size_t weight_at = 0; weight_at < weights_in.parts; ++weight_at) {
                    skin_to[40 + skin_half * 4 + weight_at] =
                        skin_from[weights_in.offset + weight_at];
                }
            }
            if (now.skin[0].parts == 0) {
                skin_to[40] = 255; // one joint carries the whole vertex
            }
        }
        vertices = std::move(relaid);
    }

    mesh = {std::move(vertices), std::move(indices), now.origin, before.origin, now.bones, before.bones};
'@
$text = Swap-Text $text @'
                const bool steady = choice.empty() && oot_live_dlss && oot_live_dlss->UsesFsr4();
                if (choice != "off" && !steady) {
                    want = VideoCommon::OcarinaJitter(index, truncated_edges);
                }
'@ @'
                // For tests (EDEN_NX2_ARC_TEST): "xnojitter" leaves the offsets out with every
                // upscaler, "xjitterhalf" lets them reach half as far about their middle.
                static const bool test_steady = VideoCommon::ArcTest("xnojitter");
                static const bool test_half = VideoCommon::ArcTest("xjitterhalf");
                const bool steady =
                    test_steady || (choice.empty() && oot_live_dlss && oot_live_dlss->UsesFsr4());
                if (choice != "off" && !steady) {
                    want = VideoCommon::OcarinaJitter(index, truncated_edges);
                    if (test_half) {
                        const f32 middle = truncated_edges ? 0.5f : 0.0f;
                        want[0] = middle + (want[0] - middle) * 0.5f;
                        want[1] = middle + (want[1] - middle) * 0.5f;
                    }
                }
'@
Save-Source $path $text
'Ocarina: test switches for XeSS (EDEN_NX2_ARC_TEST: xnojitter, xjitterhalf, xmask, xhdr, xskin, xdepth)'

# ---- 10. XeSS in Ocarina of Time takes what the tests of section 9 found on the Arc (2026-12-31), without a variable:
#      the scene is drawn without the sub-pixel offsets and XeSS is told none, as FSR 4 has it since section 1 (the lit
#      hat, sword and clothes flickered less), and the skinned meshes of other vertex layouts than Link's get their own
#      motion (the bunny hood's ears left no trail in a slow turn). Both only where XeSS draws the picture: FSR 4,
#      FSR 3.1 and DLSS stay as they are. EDEN_OOT_JITTER=center, edge or on still draws the offsets, off draws none.
#   xjitter      (new) XeSS as before this section: the offsets are drawn and XeSS is told them half a pixel lower
#   xjitterhalf  as in section 9; it draws the offsets for XeSS like xjitter
#   xnojitter    as in section 9: no offsets with any upscaler, whatever else is set
#   xnoskin      (new) XeSS as before this section: only the meshes of Link's layout have their own motion
#   xskin        as in section 9: the other layouts with every upscaler (it wins over xnoskin)
$path = 'video_core/renderer_vulkan/vk_ocarina_camera_motion.h'
$text = Read-Source $path
$text = Swap-Text $text @'
    [[nodiscard]] bool UsesFsr4() const;
'@ @'
    [[nodiscard]] bool UsesFsr4() const;
    /// XeSS makes the picture: FSR 4 does not, and XeSS is there and has not failed.
    [[nodiscard]] bool UsesXess() const;
'@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/vk_ocarina_camera_motion.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
    bool UsesFsr4() const {
        return fsr4 && !fsr4->Failed();
    }
'@ @'
    bool UsesFsr4() const {
        return fsr4 && !fsr4->Failed();
    }

    /// What Record asks before it gives a frame to XeSS.
    bool UsesXess() const {
        return xess && !xess->Failed() && !UsesFsr4();
    }
'@
$text = Swap-Text $text @'
bool OcarinaUpscaler::UsesFsr4() const {
    return impl->UsesFsr4();
}
'@ @'
bool OcarinaUpscaler::UsesFsr4() const {
    return impl->UsesFsr4();
}

bool OcarinaUpscaler::UsesXess() const {
    return impl->UsesXess();
}
'@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/vk_xess_upscaler.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
        // For tests (EDEN_NX2_ARC_TEST=xnojitter): no offsets are drawn, so nothing is taken off.
        const bool unshifted =
            choice == "center" || choice == "off" || VideoCommon::ArcTest("xnojitter");
        return unshifted ? 0.0f : 0.5f;
'@ @'
        // Unless EDEN_OOT_JITTER asks for them no offsets are drawn for XeSS, so nothing is taken
        // off (UpdateOcarinaJitter in vk_rasterizer.cpp decides the same way). For tests
        // (EDEN_NX2_ARC_TEST): "xjitter" and "xjitterhalf" draw them as before, "xnojitter"
        // leaves them out whatever else is set.
        const bool undrawn = choice.empty() && !VideoCommon::ArcTest("xjitter") &&
                             !VideoCommon::ArcTest("xjitterhalf");
        const bool unshifted = choice == "center" || choice == "off" || undrawn ||
                               VideoCommon::ArcTest("xnojitter");
        return unshifted ? 0.0f : 0.5f;
'@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/vk_rasterizer.h'
$text = Read-Source $path
$text = Swap-Text $text @'
        u32 skin_stride{48};
        std::array<SkinInput, 4> skin{};
'@ @'
        u32 skin_stride{48};
        std::array<SkinInput, 4> skin{};
        /// Taken only because the other layouts are (oot_skins_taken, or the test "xskin"):
        /// another layout than Link's, or Link's with its bones one bank further.
        bool skin_other{};
'@
$text = Swap-Text $text @'
    std::vector<OcarinaActorPose> oot_actors;
    std::vector<OcarinaActorPose> oot_previous_actors;
'@ @'
    std::vector<OcarinaActorPose> oot_actors;
    std::vector<OcarinaActorPose> oot_previous_actors;
    /// The skinned meshes of other vertex layouts than Link's are taken too: where XeSS draws
    /// the picture. ReadOcarinaActors decides it with each frame it reads; the draws after it,
    /// on either thread, take theirs by it.
    std::atomic<bool> oot_skins_taken{};
'@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/vk_rasterizer.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
    // For tests (EDEN_NX2_ARC_TEST=xskin): the vertices of other sizes too.
    static const bool other_skins = VideoCommon::ArcTest("xskin");
'@ @'
    // The vertices of other sizes too where XeSS draws the picture (ReadOcarinaActors decides),
    // and for tests (EDEN_NX2_ARC_TEST=xskin) with every upscaler.
    static const bool skins_forced = VideoCommon::ArcTest("xskin");
    const bool other_skins = skins_forced || oot_skins_taken.load(std::memory_order_relaxed);
'@
$text = Swap-Text $text @'
                // Where FSR 3.1 or XeSS took over, they get them.
                // For tests (EDEN_NX2_ARC_TEST): "xnojitter" leaves the offsets out with every
                // upscaler, "xjitterhalf" lets them reach half as far about their middle.
                static const bool test_steady = VideoCommon::ArcTest("xnojitter");
                static const bool test_half = VideoCommon::ArcTest("xjitterhalf");
                const bool steady =
                    test_steady || (choice.empty() && oot_live_dlss && oot_live_dlss->UsesFsr4());
'@ @'
                // XeSS has them left out too: with them the lit hat, sword and clothes flickered
                // on the Arc as well. Any EDEN_OOT_JITTER but "off" keeps them there for it.
                // Where FSR 3.1 took over, it gets them.
                // For tests (EDEN_NX2_ARC_TEST): "xnojitter" leaves the offsets out with every
                // upscaler, "xjitterhalf" lets them reach half as far about their middle, and
                // that one or "xjitter" draws them for XeSS as before (XessJitterShift in
                // vk_xess_upscaler.cpp decides the same way).
                static const bool test_steady = VideoCommon::ArcTest("xnojitter");
                static const bool test_half = VideoCommon::ArcTest("xjitterhalf");
                static const bool xess_jittered = test_half || VideoCommon::ArcTest("xjitter");
                const bool steady =
                    test_steady ||
                    (choice.empty() && oot_live_dlss &&
                     (oot_live_dlss->UsesFsr4() ||
                      (!xess_jittered && oot_live_dlss->UsesXess())));
'@
$text = Swap-Text $text @'
    // For tests (EDEN_NX2_ARC_TEST=xskin): the skinned meshes of other vertex layouts are taken
    // too. Where their weights (inputs 4 and 5, bytes) and their joints (inputs 6 and 7, bytes
    // or words) lie is noted here, and ReadOcarinaActor brings them into Link's layout.
    static const bool other_skins = VideoCommon::ArcTest("xskin");
'@ @'
    // Where XeSS draws the picture (ReadOcarinaActors decides), and for tests
    // (EDEN_NX2_ARC_TEST=xskin) with every upscaler, the skinned meshes of other vertex layouts
    // are taken too. Where their weights (inputs 4 and 5, bytes) and their joints (inputs 6 and
    // 7, bytes or words) lie is noted here, and ReadOcarinaActor brings them into Link's layout.
    // Asked once for the whole draw: the pose says by what it was taken (skin_other).
    static const bool skins_forced = VideoCommon::ArcTest("xskin");
    const bool other_skins = skins_forced || oot_skins_taken.load(std::memory_order_relaxed);
'@
$text = Swap-Text $text @'
    pose.skin_stride = vertex_bytes;
    pose.skin = skin_inputs;
'@ @'
    pose.skin_stride = vertex_bytes;
    pose.skin = skin_inputs;
    pose.skin_other = !links_layout;
'@
$text = Swap-Text $text @'
        // For tests (xskin): some programs keep the bones one bank further (the survey in the log).
        if (index == 7 && size == 13568 && !bones_found) {
            device_memory.ReadBlockUnsafe(binding.device_addr, pose.bones.data(), sizeof(pose.bones));
            bones_found = true;
        }
'@ @'
        // With the other layouts: some programs keep the bones one bank further (the survey in
        // the log).
        if (index == 7 && size == 13568 && !bones_found) {
            device_memory.ReadBlockUnsafe(binding.device_addr, pose.bones.data(), sizeof(pose.bones));
            bones_found = true;
            pose.skin_other = true;
        }
'@
$text = Swap-Text $text @'
void RasterizerVulkan::ReadOcarinaActors(std::vector<OcarinaActorMesh>& meshes) {
    const bool noted = render_trace_frame % 600 == 0;
'@ @'
void RasterizerVulkan::ReadOcarinaActors(std::vector<OcarinaActorMesh>& meshes) {
    const bool noted = render_trace_frame % 600 == 0;
    // The skinned meshes of other vertex layouts than Link's have their own motion where XeSS
    // draws the picture: without it the bunny hood's ears left trails there. Decided here with
    // each frame, where the upscaler is known, for the draws that follow. For tests
    // (EDEN_NX2_ARC_TEST): "xskin" takes them with every upscaler, "xnoskin" with none.
    static const bool skins_forced = VideoCommon::ArcTest("xskin");
    static const bool skins_for_xess = !VideoCommon::ArcTest("xnoskin");
    const bool skins_now =
        skins_forced || (skins_for_xess && oot_live_dlss && oot_live_dlss->UsesXess());
    oot_skins_taken.store(skins_now, std::memory_order_relaxed);
'@
$text = Swap-Text $text @'
            const bool read = before != nullptr &&
                              (bytes < 6'000'000 || now.index_count == OOT_LINK_INDICES) &&
                              ReadOcarinaActor(now, *before, mesh);
'@ @'
            // What was taken for XeSS is left out once another upscaler draws the picture.
            const bool read = before != nullptr && (skins_now || !now.skin_other) &&
                              (bytes < 6'000'000 || now.index_count == OOT_LINK_INDICES) &&
                              ReadOcarinaActor(now, *before, mesh);
'@
Save-Source $path $text
'Ocarina: XeSS without the sub-pixel offsets and with the motion of the other skinned meshes (tests: xjitter, xnoskin)'

# ---- 11. FlyHigh on a GPU too slow for it (the Arc 140V in Ocarina of Time, 2026-12-31): it finishes a frame now and
#      then, which ended every row of misses, so it never gave way to optical flow and showed 1 to 5 made frames a
#      second where optical flow shows about 10 (v5 went to optical flow at the first miss). Now an integrated GPU
#      hands the session to optical flow at its first miss, as v5 did, and on any other GPU the misses of the last
#      minute count too: the fourth of them does it. A hitch there gives one or two.
$path = 'video_core/renderer_vulkan/present/flyhigh_frame_gen.h'
$text = Read-Source $path
$text = Swap-Text $text @'
    u32 misses_in_a_row{};
'@ @'
    u32 misses_in_a_row{};
    // The misses since misses_since, which is at most MISS_WINDOW ago.
    u32 misses_lately{};
    std::chrono::steady_clock::time_point misses_since{};
    // An integrated GPU: too slow for FlyHigh once it has missed a deadline.
    bool integrated{};
'@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/present/flyhigh_frame_gen.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
constexpr u32 MAX_MISSES_IN_A_ROW = 5;
'@ @'
constexpr u32 MAX_MISSES_IN_A_ROW = 5;
// A GPU too slow for FlyHigh still finishes a frame now and then, which ends a row of misses: so
// the misses of the last minute count as well.
constexpr u32 MAX_MISSES_LATELY = 4;
constexpr auto MISS_WINDOW = std::chrono::seconds{60};
'@
$text = Swap-Text $text @'
    const auto physical = device.GetPhysical();
'@ @'
    integrated = device.IsIntegrated();
    const auto physical = device.GetPhysical();
'@
$text = Swap-Text $text @'
        ++misses;
        if (++misses_in_a_row >= MAX_MISSES_IN_A_ROW) {
'@ @'
        ++misses;
        if (integrated) {
            Fail("a deadline missed on an integrated GPU");
        }
        if (now - misses_since > MISS_WINDOW) {
            misses_since = now;
            misses_lately = 0;
        }
        if (++misses_lately >= MAX_MISSES_LATELY) {
            Fail(fmt::format("{} deadlines missed within a minute", misses_lately));
        }
        if (++misses_in_a_row >= MAX_MISSES_IN_A_ROW) {
'@
Save-Source $path $text
'FlyHigh: gives way to optical flow at the first miss on an integrated GPU, after four within a minute elsewhere'

# ---- 12. the add-ons page of a game: updates and DLC first, the mods below, both on one page;
# the two chips and the mod buttons stay in a row above the scrolling part
$path = 'lichii/spotlight/settings_page.h'
$text = Read-Source $path
$text = Swap-Text $text @'
    void SetAdvancedSections(int category, QList<AdvancedSection> sections,
                             QStringList removed = {});
'@ @'
    void SetAdvancedSections(int category, QList<AdvancedSection> sections,
                             QStringList removed = {});
    /// All chip groups of the category stay on the page. Its chips, with `actions` at their
    /// right, stay in a row above the scrolling part, and a chip goes to the top of its group.
    void SetChipsJump(int category, QWidget* actions = nullptr);
'@
$text = Swap-Text $text @'
        QString active_chip;
'@ @'
        QString active_chip;
        bool chips_jump = false;
        QWidget* pinned = nullptr;
'@
Save-Source $path $text

$path = 'lichii/spotlight/settings_page.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
    auto* chips = new ChipBar;
    layout->addWidget(chips);
    auto* columns = new SectionColumns;
    layout->addWidget(columns);
    static_cast<QVBoxLayout*>(entry.panel->layout())->addWidget(area);
    entry.chips = chips;
    entry.columns = columns;
'@ @'
    // A category whose chips jump has them in its fixed row already.
    if (entry.chips == nullptr) {
        auto* chips = new ChipBar;
        layout->addWidget(chips);
        entry.chips = chips;
    }
    auto* columns = new SectionColumns;
    layout->addWidget(columns);
    static_cast<QVBoxLayout*>(entry.panel->layout())->addWidget(area);
    entry.columns = columns;
'@
$text = Swap-Text $text @'
            categories[category].active_chip = chip_label;
            RefreshCategory(category);
            scroll->verticalScrollBar()->setValue(0);
'@ @'
            auto& chosen = categories[category];
            chosen.active_chip = chip_label;
            RefreshCategory(category);
            int top = 0;
            if (chosen.chips_jump) {
                // Every group is on the page: go to the first shown section of this one.
                for (const auto* each : chosen.section_widgets) {
                    if (!each->isHidden() && scroll->widget()->isAncestorOf(each) &&
                        each->property("chipGroup").toString() == chip_label) {
                        top = std::max(0, each->mapTo(scroll->widget(), QPoint(0, 0)).y() - 12);
                        break;
                    }
                }
            }
            scroll->verticalScrollBar()->setValue(top);
'@
$text = Swap-Text $text @'
void SettingsPage::SetAdvancedSections(int category, QList<AdvancedSection> sections,
'@ @'
void SettingsPage::SetChipsJump(int category, QWidget* actions) {
    auto& entry = categories[category];
    entry.chips_jump = true;
    if (entry.pinned != nullptr) {
        return;
    }
    // A row between the page's title and its scrolling part: the chips, then the actions.
    auto* row = new QWidget;
    row->setProperty("spotlightTransparent", true);
    auto* layout = new QHBoxLayout(row);
    layout->setContentsMargins(40, 0, 40, 12);
    layout->setSpacing(12);
    auto* chips = new ChipBar;
    layout->addWidget(chips, 1);
    if (actions != nullptr) {
        layout->addWidget(actions, 0, Qt::AlignRight | Qt::AlignVCenter);
    }
    main_column->insertWidget(1, row);
    row->hide();
    entry.chips = chips;
    entry.pinned = row;
}

void SettingsPage::SetAdvancedSections(int category, QList<AdvancedSection> sections,
'@
$text = Swap-Text $text @'
        categories[current_category].panel->hide();
        const int previous_parent = categories[current_category].parent;
'@ @'
        categories[current_category].panel->hide();
        if (auto* row = categories[current_category].pinned) {
            row->hide();
        }
        const int previous_parent = categories[current_category].parent;
'@
$text = Swap-Text $text @'
            chip->setChecked(chip->text() == active);
        }
        if (!filtering) {
'@ @'
            chip->setChecked(!entry.chips_jump && chip->text() == active);
        }
        if (!filtering && !entry.chips_jump) {
'@
$text = Swap-Text $text @'
        entry.columns->parentWidget()->setVisible(sections);
'@ @'
        entry.columns->parentWidget()->setVisible(sections);
        if (entry.pinned != nullptr) {
            entry.pinned->setVisible(sections && !filtering && index == current_category);
        }
'@
Save-Source $path $text

$path = 'lichii/configuration/configure_per_game.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
    settings_page->SetAdvancedSections(
        addons, {
                    {tr("Your own files"),
                     tr("Cheats included"),
                     0,
                     {QStringLiteral("addon_own")},
                     mods_chip,
                     mod_actions},
                    {tr("From the Mod Store"), {}, 0, {QStringLiteral("addon_store")}, mods_chip},
                    {tr("Game version"), {}, 0, {QStringLiteral("addon_version")}, content_chip},
'@ @'
    // Updates and DLC first and the mods below them, on one page. The two chips go to their part
    // and stay, with the mod buttons, above the scrolling part.
    settings_page->SetChipsJump(addons, mod_actions);
    settings_page->SetAdvancedSections(
        addons, {
                    {tr("Game version"), {}, 0, {QStringLiteral("addon_version")}, content_chip},
'@
$text = Swap-Text $text @'
                     {QStringLiteral("addon_content")},
                     content_chip},
                });
'@ @'
                     {QStringLiteral("addon_content")},
                     content_chip},
                    {tr("Your own files"),
                     tr("Cheats included"),
                     0,
                     {QStringLiteral("addon_own")},
                     mods_chip},
                    {tr("From the Mod Store"), {}, 0, {QStringLiteral("addon_store")}, mods_chip},
                });
'@
Save-Source $path $text
'Add-ons page: updates and DLC first, mods below, chips and mod buttons in a fixed row'

# ---- 13. optical flow: no motion search for a game frame that gets no generated frame (P4-1),
# and no second look at "no motion" where the coarse level found none (P4-2)
$path = 'video_core/renderer_vulkan/present/optical_flow_frame_gen.h'
$text = Read-Source $path
$text = Swap-Text $text @'
                 VkImageView current_view, u64 frame_count);
'@ @'
                 VkImageView current_view, u64 frame_count, bool search);
'@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/present/optical_flow_frame_gen.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
                                  VkImageView, u64 frame_count) {
'@ @'
                                  VkImageView, u64 frame_count, bool search) {
'@
$text = Swap-Text $text @'
    scheduler.Record([this, current_frame, parity](vk::CommandBuffer cmdbuf) {
        CopyImageToImage(cmdbuf, *m_current_image, *m_history_image, m_extent);
        CopyImageToImage(cmdbuf, current_frame, *m_current_image, m_extent);
        RecordFlow(cmdbuf, parity, true);
    });

    m_flow_valid = true;
'@ @'
    // The copies and the luma pyramid are made for every frame, so the next pair is whole. The
    // motion search, the costly part, reads only the two pyramids and the motion of this call:
    // it runs only for a frame that gets generated frames.
    scheduler.Record([this, current_frame, parity, search](vk::CommandBuffer cmdbuf) {
        CopyImageToImage(cmdbuf, *m_current_image, *m_history_image, m_extent);
        CopyImageToImage(cmdbuf, current_frame, *m_current_image, m_extent);
        RecordFlow(cmdbuf, parity, search);
    });

    m_flow_valid = search;
'@
Save-Source $path $text

$path = 'video_core/renderer_vulkan/present/frame_gen.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
        optical_flow_chain->Process(device, scheduler, *frame->image, *frame->storage_view, count);
'@ @'
        optical_flow_chain->Process(device, scheduler, *frame->image, *frame->storage_view, count,
                                    generated);
'@
Save-Source $path $text

$path = 'video_core/host_shaders/frame_gen_flow_search.comp'
$text = Read-Source $path
$text = Swap-Text $text @'
        for (int n = 0; n < 6; ++n) {
            ivec2 predictor = ivec2(0);
            if (n < 5) {
'@ @'
        for (int n = 0; n < 6; ++n) {
            ivec2 predictor = ivec2(0);
            // The last candidate is "no motion". Where the coarse level found none, the first
            // candidate was the same and an equal cost never wins.
            if (n == 5 && own == ivec2(0)) {
                break;
            }
            if (n < 5) {
'@
Save-Source $path $text
'Optical flow: the motion search runs only for frames that get generated frames'

# ---- 14. one copy of the program at a time from one folder, of whichever version
$path = 'lichii/main.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
int main(int argc, char* argv[]) {
'@ @'
#ifdef _WIN32
#include <tlhelp32.h>

namespace {
/// The file name of another copy of this program, of this or another version, that runs from
/// the folder of this one, or nothing. Versions kept side by side share one user folder.
std::wstring OtherCopyRunning() {
    const auto lower = [](std::wstring name) {
        CharLowerBuffW(name.data(), static_cast<DWORD>(name.size()));
        return name;
    };
    std::wstring own(32768, L'\0');
    own.resize(GetModuleFileNameW(nullptr, own.data(), static_cast<DWORD>(own.size())));
    own = lower(own);
    const std::wstring folder = own.substr(0, own.find_last_of(L'\\') + 1);
    const HANDLE snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snapshot == INVALID_HANDLE_VALUE) {
        return {};
    }
    std::wstring found;
    PROCESSENTRY32W entry{};
    entry.dwSize = sizeof(entry);
    for (BOOL more = Process32FirstW(snapshot, &entry); more != FALSE && found.empty();
         more = Process32NextW(snapshot, &entry)) {
        if (entry.th32ProcessID == GetCurrentProcessId()) {
            continue;
        }
        const HANDLE process =
            OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, entry.th32ProcessID);
        if (process == nullptr) {
            continue;
        }
        std::wstring image(32768, L'\0');
        DWORD length = static_cast<DWORD>(image.size());
        if (QueryFullProcessImageNameW(process, 0, image.data(), &length) != FALSE) {
            image.resize(length);
            const std::wstring as_written = image.substr(image.find_last_of(L'\\') + 1);
            image = lower(image);
            const std::wstring file = image.substr(image.find_last_of(L'\\') + 1);
            // In this folder itself, and not one of the helpers that come with the program.
            if (image.size() == folder.size() + file.size() && image.starts_with(folder) &&
                file != L"eden-cli.exe" && file != L"lichii-updater.exe" &&
                !file.starts_with(L"vc_redist")) {
                found = as_written.substr(0, as_written.find_last_of(L'.'));
            }
        }
        CloseHandle(process);
    }
    CloseHandle(snapshot);
    return found;
}
} // namespace
#endif

int main(int argc, char* argv[]) {
'@
$text = Swap-Text $text @'
    if (StartupChecks(argv[0], &has_broken_vulkan,
'@ @'
#ifdef _WIN32
    // One copy at a time. A copy that is just closing gets a few seconds to finish first.
    if (!is_child) {
        std::wstring other = OtherCopyRunning();
        for (int tries = 0; !other.empty() && tries < 24; ++tries) {
            std::this_thread::sleep_for(std::chrono::milliseconds(250));
            other = OtherCopyRunning();
        }
        if (!other.empty()) {
            // The program's own card, as for its other notices at the start:
            // "Already running" / "A window of (name) is open. Close it, then start again."
            QApplication::setStyle(QStringLiteral("windowsvista"));
            QApplication notice_app(argc, argv);
            OverrideWindowsFont();
            Spotlight::LoadFonts();
            Spotlight::StartupPrompt::Notify(
                nullptr, Spotlight::StartupPrompt::Tone::Info,
                QString::fromStdWString(L"\uC774\uBBF8 \uC2E4\uD589 \uC911\uC785\uB2C8\uB2E4"),
                QString::fromStdWString(
                    other + L" \uCC3D\uC774 \uC5F4\uB824 \uC788\uC2B5\uB2C8\uB2E4.\n"
                            L"\uADF8 \uCC3D\uC744 \uB2EB\uC740 \uB4A4 \uB2E4\uC2DC \uCF1C "
                            L"\uC8FC\uC138\uC694."));
            return 0;
        }
    }
#endif

    if (StartupChecks(argv[0], &has_broken_vulkan,
'@
Save-Source $path $text
'One copy at a time: a second start from the same folder says so on a card and ends'

# ---- 15. the library: a file can be marked as a Switch 2 game (badge and tab only), and the
# folders of a volume that keeps a folder's time (exFAT, FAT) are listed again at a full scan
$path = 'qt_common/config/uisettings.h'
$text = Read-Source $path
$text = Swap-Text $text @'
    QStringList hidden_games;
'@ @'
    QStringList hidden_games;
    // Files, with forward slashes, that the library shows as Switch 2 games on the user's word.
    QStringList switch2_marked_games;
'@
Save-Source $path $text

$path = 'qt_common/config/qt_config.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
            UISettings::values.hidden_games.append(file);
        }
    }
    EndArray();
'@ @'
            UISettings::values.hidden_games.append(file);
        }
    }
    EndArray();

    const int switch2_size = BeginArray("switch2_marked_games");
    for (int i = 0; i < switch2_size; i++) {
        SetArrayIndex(i);
        const auto file = QString::fromStdString(ReadStringSetting(std::string("path")));
        if (!file.isEmpty()) {
            UISettings::values.switch2_marked_games.append(file);
        }
    }
    EndArray();
'@
$text = Swap-Text $text @'
    EndArray(); // hidden_games
'@ @'
    EndArray(); // hidden_games

    BeginArray(std::string("switch2_marked_games"));
    for (int i = 0; i < UISettings::values.switch2_marked_games.size(); i++) {
        SetArrayIndex(i);
        WriteStringSetting(std::string("path"),
                           UISettings::values.switch2_marked_games[i].toStdString());
    }
    EndArray(); // switch2_marked_games
'@
Save-Source $path $text

$path = 'lichii/main_window.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
        QStringList old_hidden_games = std::move(UISettings::values.hidden_games);
'@ @'
        QStringList old_hidden_games = std::move(UISettings::values.hidden_games);
        QStringList old_switch2_games = std::move(UISettings::values.switch2_marked_games);
'@
$text = Swap-Text $text @'
        UISettings::values.hidden_games = std::move(old_hidden_games);
'@ @'
        UISettings::values.hidden_games = std::move(old_hidden_games);
        UISettings::values.switch2_marked_games = std::move(old_switch2_games);
'@
$text = Swap-Text $text @'
    UISettings::values.hidden_games.clear();
'@ @'
    UISettings::values.hidden_games.clear();
    UISettings::values.switch2_marked_games.clear();
'@
Save-Source $path $text

$path = 'qt_common/game_list/model.h'
$text = Read-Source $path
$text = Swap-Text $text @'
    void UpdatePlayTime(u64 program_id);
'@ @'
    void UpdatePlayTime(u64 program_id);
    /// Whether the user marked this file as a Switch 2 game: the badge and the tab, nothing else.
    static bool IsMarkedSwitch2(const QString& game_path);
    /// Whether the library shows this file as a Switch 2 game, by its contents or by the mark.
    bool ShowsAsSwitch2(const QString& game_path) const;
    /// Sets the mark, or takes it away, in every row of that game (favorites included).
    void SetMarkedSwitch2(const QString& game_path, bool marked);
'@
Save-Source $path $text

$path = 'qt_common/game_list/model.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
void GameListModel::AddEntry(const QList<QStandardItem*>& entry_items, GameListDir* parent) {
    if (m_flat) {
'@ @'
void GameListModel::AddEntry(const QList<QStandardItem*>& entry_items, GameListDir* parent) {
    // The user's word that this file is a Switch 2 game (SetMarkedSwitch2).
    if (QStandardItem* name_item = entry_items[COLUMN_NAME];
        IsMarkedSwitch2(name_item->data(GameListItemPath::FullPathRole).toString())) {
        name_item->setData(true, GameListItemPath::Switch2Role);
    }
    if (m_flat) {
'@
$text = Swap-Text $text @'
void GameListModel::UpdatePlayTime(u64 program_id) {
'@ @'
namespace {
/// A game's file the way the settings file keeps it.
QString Switch2MarkKey(QString path) {
    path.replace(QLatin1Char('\\'), QLatin1Char('/'));
    path.replace(QStringLiteral("//"), QStringLiteral("/"));
    return path;
}

/// The name items of every row of a game's file: the row in its folder and the favorites' copy.
QList<QStandardItem*> NameItemsOfGame(const QStandardItemModel& library, const QString& game_path) {
    const QString key = Switch2MarkKey(game_path);
    QList<QStandardItem*> found;
    const auto collect = [&](const QStandardItem* parent) {
        for (int row = 0; row < parent->rowCount(); ++row) {
            QStandardItem* name_item = parent->child(row, GameListModel::COLUMN_NAME);
            if (name_item != nullptr &&
                name_item->data(GameListItem::TypeRole).toInt() ==
                    static_cast<int>(GameListItemType::Game) &&
                Switch2MarkKey(name_item->data(GameListItemPath::FullPathRole).toString())
                        .compare(key, Qt::CaseInsensitive) == 0) {
                found.append(name_item);
            }
        }
    };
    // Games sit at the top level in the flat list, and under their folder (or Favorites) in
    // the tree.
    collect(library.invisibleRootItem());
    for (int top = 0; top < library.rowCount(); ++top) {
        if (const QStandardItem* group = library.item(top)) {
            collect(group);
        }
    }
    return found;
}
} // namespace

bool GameListModel::IsMarkedSwitch2(const QString& game_path) {
    return UISettings::values.switch2_marked_games.contains(Switch2MarkKey(game_path),
                                                            Qt::CaseInsensitive);
}

bool GameListModel::ShowsAsSwitch2(const QString& game_path) const {
    const QList<QStandardItem*> name_items = NameItemsOfGame(*this, game_path);
    return !name_items.isEmpty() &&
           name_items.front()->data(GameListItemPath::Switch2Role).toBool();
}

void GameListModel::SetMarkedSwitch2(const QString& game_path, bool marked) {
    auto& games = UISettings::values.switch2_marked_games;
    const QString key = Switch2MarkKey(game_path);
    games.removeIf([&key](const QString& game) {
        return game.compare(key, Qt::CaseInsensitive) == 0;
    });
    if (marked) {
        games.append(key);
    }
    for (QStandardItem* name_item : NameItemsOfGame(*this, game_path)) {
        name_item->setData(marked, GameListItemPath::Switch2Role);
    }
}

void GameListModel::UpdatePlayTime(u64 program_id) {
'@
Save-Source $path $text

$path = 'lichii/game/game_list.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
            [this, game_file, is_hidden] { SetGameHidden(game_file, !is_hidden); });
'@ @'
            [this, game_file, is_hidden] { SetGameHidden(game_file, !is_hidden); });
    // The badge and the tab only. A Switch 2 edition packed around the Switch 1 program reads as
    // a Switch 1 game, and shares the title ID and the artwork with the Switch 1 release.
    const bool is_marked_switch2 = GameListModel::IsMarkedSwitch2(game_file);
    if (program_id != 0 && (is_marked_switch2 || !item_model->ShowsAsSwitch2(game_file))) {
        QAction* mark_switch2 = context_menu.addAction(
            OwnText("Show as a Switch 2 game", u"Switch 2 \uAC8C\uC784\uC73C\uB85C \uD45C\uC2DC"));
        mark_switch2->setCheckable(true);
        mark_switch2->setChecked(is_marked_switch2);
        connect(mark_switch2, &QAction::triggered, this, [this, game_file](bool checked) {
            item_model->SetMarkedSwitch2(game_file, checked);
            ApplyFilter();
            m_currentView->viewport()->update();
            emit SaveConfig();
        });
    }
'@
Save-Source $path $text

$path = 'qt_common/game_list/worker.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
#include <QSet>
'@ @'
#include <QSet>
#include <QStorageInfo>
'@
$text = Swap-Text $text @'
void AppendStamp(QDataStream& stream, const QString& path) {
'@ @'
/// Whether a folder's time changes when something is put into the folder. On exFAT and FAT it
/// does not, so a game added there while the program was closed was never seen.
bool FolderTimesFollowContents(const QString& path) {
    return !QStorageInfo{path}.fileSystemType().toUpper().contains("FAT");
}

void AppendStamp(QDataStream& stream, const QString& path) {
'@
$text = Swap-Text $text @'
        if (stopped() || InstalledType(source.path)) {
            continue;
        }

        const auto read = [&](const fs::path& path) {
'@ @'
        if (stopped() || InstalledType(source.path)) {
            continue;
        }
        // A full scan lists such a volume's folders again; the files keep their own check.
        const bool list_again =
            changed_paths.isEmpty() && !FolderTimesFollowContents(source.path);

        const auto read = [&](const fs::path& path) {
'@
$text = Swap-Text $text @'
                                     return Scan::InDirectory(key, changed);
                                 }));
'@ @'
                                     return Scan::InDirectory(key, changed);
                                 })) ||
                                list_again;
'@
Save-Source $path $text

# ---- 16. the lobby: a right-click on the selected game's name copies the whole name
$path = 'lichii/spotlight/hero.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
#include <algorithm>

#include <QHBoxLayout>
#include <QLabel>
#include <QMouseEvent>
'@ @'
#include <algorithm>
#include <string>

#include <QClipboard>
#include <QGuiApplication>
#include <QHBoxLayout>
#include <QLabel>
#include <QLocale>
#include <QMenu>
#include <QMouseEvent>
'@
$text = Swap-Text $text @'
#include "lichii/spotlight/widgets.h"

namespace Spotlight {

namespace {
'@ @'
#include "lichii/spotlight/widgets.h"
#include "qt_common/config/uisettings.h"

namespace Spotlight {

namespace {

/// This build's own texts: the translations do not have them.
QString OwnText(const char* english, const char16_t* korean) {
    const std::string& language = UISettings::values.language.GetValue();
    // Without a choice in the settings, the translations follow the system too.
    const bool is_korean = language.empty() ? QLocale().language() == QLocale::Korean
                                            : language.starts_with("ko");
    return is_korean ? QString::fromUtf16(korean) : QString::fromLatin1(english);
}
'@
$text = Swap-Text $text @'
    title->setTextFormat(Qt::PlainText);
    column->addWidget(title);
'@ @'
    title->setTextFormat(Qt::PlainText);
    // A right-click on the name copies the whole name, also when the label cuts it short.
    title->setContextMenuPolicy(Qt::CustomContextMenu);
    connect(title, &QWidget::customContextMenuRequested, this, [this](const QPoint& at) {
        if (!has_game || title_text.isEmpty()) {
            return;
        }
        QMenu copy_menu(this);
        QAction* copy_name =
            copy_menu.addAction(OwnText("Copy name", u"\uC774\uB984 \uBCF5\uC0AC"));
        connect(copy_name, &QAction::triggered, this,
                [this] { QGuiApplication::clipboard()->setText(title_text); });
        copy_menu.exec(title->mapToGlobal(at));
    });
    column->addWidget(title);
'@
Save-Source $path $text

# ---- 17. the lobby: a left click on the selected game's name offers the copy too
$path = 'lichii/spotlight/hero.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
#include <algorithm>
#include <string>
'@ @'
#include <algorithm>
#include <functional>
#include <string>
#include <utility>
'@
$text = Swap-Text $text @'
// Hero content with every row shown: metadata 24, title 50, online 20, gap 8, buttons 44 and five
'@ @'
/// Calls back for a left click on the text of a label, not on the empty part beside the text.
class TextClick final : public QObject {
public:
    TextClick(QLabel* label_, std::function<void(const QPoint&)> clicked_)
        : QObject(label_), label(label_), clicked(std::move(clicked_)) {
        label->installEventFilter(this);
    }

protected:
    bool eventFilter(QObject* watched, QEvent* event) override {
        if (event->type() == QEvent::MouseButtonPress) {
            const auto* mouse = static_cast<QMouseEvent*>(event);
            const QPoint at = mouse->position().toPoint();
            if (mouse->button() == Qt::LeftButton &&
                at.x() <= label->fontMetrics().horizontalAdvance(label->text())) {
                clicked(at);
                return true;
            }
        }
        return QObject::eventFilter(watched, event);
    }

private:
    QLabel* label;
    std::function<void(const QPoint&)> clicked;
};

// Hero content with every row shown: metadata 24, title 50, online 20, gap 8, buttons 44 and five
'@
$text = Swap-Text $text @'
    // A right-click on the name copies the whole name, also when the label cuts it short.
    title->setContextMenuPolicy(Qt::CustomContextMenu);
    connect(title, &QWidget::customContextMenuRequested, this, [this](const QPoint& at) {
        if (!has_game || title_text.isEmpty()) {
            return;
        }
        QMenu copy_menu(this);
        QAction* copy_name =
            copy_menu.addAction(OwnText("Copy name", u"\uC774\uB984 \uBCF5\uC0AC"));
        connect(copy_name, &QAction::triggered, this,
                [this] { QGuiApplication::clipboard()->setText(title_text); });
        copy_menu.exec(title->mapToGlobal(at));
    });
'@ @'
    // A click on the name, left or right, offers to copy the whole name, also when the label cuts
    // it short.
    const auto offer_copy = [this](const QPoint& at) {
        if (!has_game || title_text.isEmpty()) {
            return;
        }
        QMenu copy_menu(this);
        QAction* copy_name =
            copy_menu.addAction(OwnText("Copy name", u"\uC774\uB984 \uBCF5\uC0AC"));
        connect(copy_name, &QAction::triggered, this,
                [this] { QGuiApplication::clipboard()->setText(title_text); });
        copy_menu.exec(title->mapToGlobal(at));
    };
    title->setContextMenuPolicy(Qt::CustomContextMenu);
    connect(title, &QWidget::customContextMenuRequested, this, offer_copy);
    new TextClick(title, offer_copy);
'@
Save-Source $path $text

# ---- 18. tools for upstream commits: a commit's .diff is fetched, checked against its SHA-256 and applied hunk by hunk.
# A hunk goes in only where its old text (context and removed lines, whole lines) stands exactly once, or where -Pick
# names which of several places is meant. Anything else stops the build. Tests and documentation are left out.
$UpstreamDir = if ($env:UPSTREAM_DIFFS) { $env:UPSTREAM_DIFFS } else { Join-Path ([IO.Path]::GetTempPath()) 'upstream_diffs' }
function Get-Upstream($sha, $sum) {
    $file = Join-Path $UpstreamDir "$sha.diff"
    if (-not (Test-Path $file)) {
        if (-not (Test-Path $UpstreamDir)) { New-Item -ItemType Directory $UpstreamDir -Force | Out-Null }
        $url = "https://github.com/zortos293/Lichii/commit/$sha.diff"
        for ($try = 1; ; $try++) {
            try { Invoke-WebRequest -Uri $url -OutFile $file -UseBasicParsing; break }
            catch { if ($try -ge 5) { throw }; Start-Sleep -Seconds (5 * $try) }
        }
    }
    $got = (Get-FileHash $file -Algorithm SHA256).Hash.ToLower()
    if ($got -ne $sum) { throw "checksum of $sha.diff: $got" }
    [IO.File]::ReadAllText($file) -replace "`r", ''
}
function Use-Upstream($sha, $sum, [string[]]$Only = @('src/*'), [string[]]$Skip = @(), [hashtable]$Pick = @{}) {
    $lines = (Get-Upstream $sha $sum).TrimEnd("`n") -split "`n"
    $used = @{}
    $path = ''; $isNew = $false; $hunk = 0; $old = $null; $new = $null; $text = $null; $take = $false; $done = 0
    $flush = {
        if ($null -ne $old -and $take) {
            $key = "$path#$hunk"
            if ($Skip -contains $key) { $used[$key] = $true }
            elseif ($isNew) {
                if ($null -ne $text) { throw "$key : a second hunk for a new file" }
                $text = ($new -join "`n") + "`n"
            } else {
                if ($null -eq $text) {
                    $text = [IO.File]::ReadAllText("$Root/$path")
                    if ($text.Contains("`r")) { throw "$path has CR line ends" }
                }
                $body = "`n" + $text; if (-not $body.EndsWith("`n")) { $body += "`n" }
                $from = "`n" + ($old -join "`n") + "`n"; $to = "`n" + ($new -join "`n") + "`n"
                $at = New-Object 'Collections.Generic.List[int]'
                for ($i = $body.IndexOf($from, [StringComparison]::Ordinal); $i -ge 0; $i = $body.IndexOf($from, $i + 1, [StringComparison]::Ordinal)) { $at.Add($i) }
                $which = 0
                if ($at.Count -eq 0) { throw "$key : old text not found" }
                if ($at.Count -gt 1) {
                    if (-not $Pick.ContainsKey($key)) { throw "$key : old text stands $($at.Count) times" }
                    $which = [int]$Pick[$key] - 1; $used[$key] = $true
                    if ($which -lt 0 -or $which -ge $at.Count) { throw "$key : no place $($Pick[$key])" }
                } elseif ($Pick.ContainsKey($key)) { throw "$key : stands once, -Pick not needed" }
                $body = $body.Substring(0, $at[$which]) + $to + $body.Substring($at[$which] + $from.Length)
                $text = $body.Substring(1)
            }
            $done++
        }
        $old = $null; $new = $null
    }
    $save = {
        if ($take -and $null -ne $text) {
            $dir = Split-Path "$Root/$path"
            if (-not (Test-Path $dir)) { New-Item -ItemType Directory $dir -Force | Out-Null }
            [IO.File]::WriteAllText("$Root/$path", $text, $enc)
        }
        $text = $null
    }
    foreach ($l in ($lines + 'diff --git a/end b/end')) {
        if ($l.StartsWith('diff --git ')) {
            . $flush; . $save
            if ($l -notmatch '^diff --git a/(\S+) b/(\S+)$') { throw "diff line: $l" }
            if ($Matches[1] -ne $Matches[2]) { throw "renamed: $l" }
            $path = $Matches[2]; $isNew = $false; $hunk = 0
            $take = $path -ne 'end' -and $path -notlike 'src/tests/*' -and $path -notlike '*.md' -and
                    @($Only | Where-Object { $path -like $_ }).Count -gt 0
            if ($take -and $Skip -contains $path) { $take = $false; $used[$path] = $true }
            continue
        }
        if ($null -eq $old) {
            if ($l.StartsWith('new file mode')) { $isNew = $true }
            elseif ($take -and ($l.StartsWith('deleted file mode') -or $l.StartsWith('rename ') -or $l.StartsWith('Binary files') -or $l.StartsWith('GIT binary'))) { throw "$path : $l" }
        }
        if ($l.StartsWith('@@ ')) {
            . $flush
            $hunk++; $old = New-Object 'Collections.Generic.List[string]'; $new = New-Object 'Collections.Generic.List[string]'
            continue
        }
        if ($null -ne $old) {
            if ($l -eq '') { $old.Add(''); $new.Add('') }
            elseif ($l[0] -eq ' ') { $old.Add($l.Substring(1)); $new.Add($l.Substring(1)) }
            elseif ($l[0] -eq '-') { $old.Add($l.Substring(1)) }
            elseif ($l[0] -eq '+') { $new.Add($l.Substring(1)) }
            elseif ($l[0] -ne '\') { throw "$path#$hunk : line $l" }
        }
    }
    foreach ($k in (@($Skip) + @($Pick.Keys))) { if (-not $used.ContainsKey($k)) { throw "$sha : nothing matched $k" } }
    if ($done -eq 0) { throw "$sha : no hunk taken" }
    "$($sha.Substring(0, 8)): $done hunks"
}

# ---- 19. Upstream shader fixes: #4331, #4370, #4389, #4390, #4399.
# ---- shaders: five upstream commits for the shader cache writer, the precache count and the recompiler

# #4331: relinked cache records are shared with the writer and written in batches of at most 4 MiB.
# The third hunk of vk_pipeline_cache.cpp by hand: our RelinkUsedPipelines has no compute argument.
Use-Upstream '1936ea165395959916cb168174c954413d990040' '973bef4c3625b04683c15813cfb16400b695b6ebee3dc13267bbbab9343bcdff' -Skip @('src/video_core/renderer_vulkan/vk_pipeline_cache.cpp#3')
$path = 'video_core/renderer_vulkan/vk_pipeline_cache.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
            for (const CacheV2::LogAppend& append :
                 RelinkUsedPipelines(log->parsed.live, relinked_appends, MaxUsedPipelineAge(device),
                                     used_pipelines)) {
'@ @'
            for (const CacheV2::LogAppend& append : RelinkUsedPipelines(
                     log->parsed.live, *relinked_appends, MaxUsedPipelineAge(device),
                     used_pipelines)) {
'@
Save-Source $path $text

# #4370: the loading bar shows 100% only when all is done, and the precache reports its last count.
Use-Upstream '6976d1d99c5b0339d4a0514cff89484f9ccdb2f8' '328bc90ee77c13191961b57accfa4c00c9da21dbb2d0750ebe9addef2b3a07e5'

# #4389: uniform ISETP.EX. The first hunk by hand: upstream's line above it names more opcodes.
Use-Upstream '1537e116de624dd84d879712ad550322efe1b9e0' 'a67cfe823cd2d6918852f64b695a23f95e22219fdf43b60f8c73256ee4e8d905' -Skip @('src/shader_recompiler/frontend/ampere/lower_to_maxwell.h#1')
$path = 'shader_recompiler/frontend/ampere/lower_to_maxwell.h'
$text = Read-Source $path
$text = Swap-Text $text @'
            const u32 reg = insn.Bits(bit, 8);
            if (reg >= (uses_uniform_bank ? high_uniform_base : 246U) && reg < 255)
                requires_shadow = true;
'@ @'
            // Uniform comparisons keep the low-word predicate at bits 68-71 in the EX form.
            if (bit == 64 && (opcode == 0x28c || opcode == 0x88c)) continue;
            const u32 reg = insn.Bits(bit, 8);
            if (reg >= (uses_uniform_bank ? high_uniform_base : 246U) && reg < 255)
                requires_shadow = true;
'@
# #4390: uniform SHF.R.U64, low result. By hand: upstream has lines here that our tree lacks.
$text = Swap-Text $text @'
            if (opcode == 0x219 && shift_operand &&
                (insn.words[2] & ~0xffU) == 0x00001200U) {
'@ @'
            const u32 fast_mask = opcode == 0xc19 ? ~0x08000000U : ~0U;
            if ((opcode == 0x219 || opcode == 0xc19) && shift_operand && shift != ~0U &&
                (insn.words[2] & fast_mask & ~0xffU) == 0x00001200U) {
'@
Save-Source $path $text

# #4399: fewer allocations in the recompiler's passes. Without structured_control_flow.cpp:
# the function it changes (EmptyUnreachedBlocks) is not in our tree.
Use-Upstream '9b068d4f439a0a7e7147d625145f2e5372397d87' '99e70bc6e0ee672948e37e1ded7b7d0c8ea584f688d1f665370577d1640c3612' -Skip @('src/shader_recompiler/frontend/maxwell/structured_control_flow.cpp')

# ---- 20. Upstream library and install fixes: #4350, #4412, #4392, #4349, #4402, and two guards round a NAND install.
# ---- v8.101 library: the game list scan, installs to the NAND, screenshots at a stop, settings scope

# #4350: a new scan forgets that the one before it had shown a cached list.
Use-Upstream '18a3a6e417fdfded4855cc40b8d711c0ec69da24' '00740a566194f8a4aecf4daac987ed020b9371c7ef8ddccbf945f712533e8962'

# #4412: the scan is stopped before a firmware or key install replaces the content factories it reads.
Use-Upstream 'abfe6cfbd088c4dabcf1e105dc85797c1c4d5e51' '83d79e4acc816f2d7070d388744ac8d69b61bd80c21d53f5bb17b85158b68ce3' -Skip @(
    'src/lichii/game/game_list.cpp', 'src/lichii/game/game_list.h#1', 'src/lichii/main_window.cpp#1',
    'src/qt_common/util/content.cpp#1', 'src/qt_common/util/content.cpp#4')

# #4392: an installed NCA is replaced by copy, rename and only then delete, with rollback.
Use-Upstream '203829e972fab46a3af3a112274795bc96c0a900' 'c68ef65a03c52b52be6649165cf376cd653c27df8f41ffdd3be5c0d28215e8df'

# #4402: whether the global or a game's settings are edited ends with the dialog.
Use-Upstream 'b9eb92dc0befc4ba4d203da389fcecceba603838' 'a2366deb5bb78ff9e1f73f2c26305d7b41d1b98dc471082cbeb4cb5fed6f3f6d' -Skip @(
    'src/lichii/configuration/configure_dialog.h#2', 'src/lichii/configuration/configure_per_game.h#2',
    'src/lichii/main_window.cpp')

# #4412 by hand, and our own hold of the scan while files are installed to the NAND.
$path = 'qt_common/game_list/model.h'
$text = Read-Source $path
$text = Swap-Text $text @'
    std::function<void()> PauseScanAndWait();
'@ @'
    std::function<void()> PauseScanAndWait();
    /// Stops the running scan, waits for it and lets no other start until the hold ends, whoever
    /// turns the scan on or asks for one meanwhile. A scan stopped or asked for starts then.
    void HoldScan(bool hold);
    bool IsScanHeld() const {
        return scan_held;
    }
'@
$text = Swap-Text $text @'
    bool scan_enabled = true;
'@ @'
    bool scan_enabled = true;
    bool scan_held = false;
    bool scan_after_hold = false;
'@
Save-Source $path $text

$path = 'qt_common/game_list/model.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
#include <QFileInfo>
'@ @'
#include <QFileInfo>
#include <QPointer>
'@
$text = Swap-Text $text @'
void GameListModel::PopulateAsync(QVector<UISettings::GameDir>& game_dirs) {
    if (!scan_enabled || system.IsPoweredOn()) {
        return;
    }
'@ @'
void GameListModel::HoldScan(bool hold) {
    if (hold == scan_held) {
        return;
    }
    scan_held = hold;
    if (hold) {
        scan_after_hold = scan_in_progress;
        StopWorker();
    } else if (std::exchange(scan_after_hold, false)) {
        PopulateAsync(UISettings::values.game_dirs);
    } else {
        ScheduleDirectoryChanges();
    }
}

void GameListModel::PopulateAsync(QVector<UISettings::GameDir>& game_dirs) {
    if (!scan_enabled || system.IsPoweredOn()) {
        return;
    }
    if (scan_held) {
        scan_after_hold = true;
        return;
    }
'@
$text = Swap-Text $text @'
    if (scan_queued || scan_in_progress || !scan_enabled || system.IsPoweredOn() ||
'@ @'
    if (scan_queued || scan_in_progress || !scan_enabled || scan_held || system.IsPoweredOn() ||
'@
$text = Swap-Text $text @'
        if (scan_in_progress || !scan_enabled || system.IsPoweredOn()) {
'@ @'
        if (scan_in_progress || !scan_enabled || scan_held || system.IsPoweredOn()) {
'@
Save-Source $path $text

$path = 'lichii/game/game_list.h'
$text = Read-Source $path
$text = Swap-Text $text @'
#include <atomic>
#include <memory>
'@ @'
#include <atomic>
#include <functional>
#include <memory>
'@
$text = Swap-Text $text @'
    std::function<void()> PauseScanAndWait();
'@ @'
    std::function<void()> PauseScanAndWait();
    /// Keeps every scan from running while files are installed to the NAND (GameListModel).
    void HoldScan(bool hold);
    bool IsScanHeld() const;
'@
Save-Source $path $text

$path = 'lichii/game/game_list.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
    item_model->SetScanEnabled(enabled, stop_worker);
}
'@ @'
    item_model->SetScanEnabled(enabled, stop_worker);
}

std::function<void()> GameList::PauseScanAndWait() {
    return item_model->PauseScanAndWait();
}

void GameList::HoldScan(bool hold) {
    item_model->HoldScan(hold);
}

bool GameList::IsScanHeld() const {
    return item_model->IsScanHeld();
}
'@
Save-Source $path $text

$path = 'qt_common/util/content.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
    std::atomic<bool> cancelled{false};
};

'@ @'
    std::atomic<bool> cancelled{false};
};

std::function<std::function<void()>()> scan_pause;

class ScanPauseGuard {
public:
    ScanPauseGuard() {
        if (scan_pause) {
            resume = scan_pause();
        }
    }
    ~ScanPauseGuard() {
        if (resume) {
            resume();
        }
    }
    ScanPauseGuard(const ScanPauseGuard&) = delete;
    ScanPauseGuard& operator=(const ScanPauseGuard&) = delete;

private:
    std::function<void()> resume;
};

'@
$text = Swap-Text $text @'
    if (key_source_location.isEmpty())
        return;

'@ @'
    if (key_source_location.isEmpty())
        return;

    const ScanPauseGuard pause;

'@
Save-Source $path $text

# #4402 by hand: the member stands first, so it is set before the pages are built.
$path = 'lichii/configuration/configure_dialog.h'
$text = Read-Source $path
$text = Swap-Text $text @'
    std::unique_ptr<Ui::ConfigureDialog> ui;
'@ @'
    Settings::ConfiguringGlobalScope configuring_global_scope{true};
    std::unique_ptr<Ui::ConfigureDialog> ui;
'@
Save-Source $path $text

$path = 'lichii/configuration/configure_per_game.h'
$text = Read-Source $path
$text = Swap-Text $text @'
    std::unique_ptr<Ui::ConfigurePerGame> ui;
'@ @'
    Settings::ConfiguringGlobalScope configuring_global_scope{false};
    std::unique_ptr<Ui::ConfigurePerGame> ui;
'@
Save-Source $path $text

$path = 'lichii/main_window.cpp'
$text = Read-Source $path
# #4412 by hand.
$text = Swap-Text $text @'
MainWindow::~MainWindow() {
'@ @'
MainWindow::~MainWindow() {
    QtCommon::Content::SetScanPause({});
'@
# #4402 by hand.
$text = Swap-Text $text @'
    Settings::SetConfiguringGlobal(true);
    settings_window_open = true;
'@ @'
    settings_window_open = true;
'@
$text = Swap-Text $text @'
    Settings::SetConfiguringGlobal(false);
    settings_window_open = true;
'@ @'
    settings_window_open = true;
'@
# #4349: no screenshot while the game shuts down. Disabled after the wait for a save state, whose
# end updates the menu.
$text = Swap-Text $text @'
    ui->action_Capture_Screenshot->setEnabled(emulation_running && !is_paused);
'@ @'
    ui->action_Capture_Screenshot->setEnabled(emulation_running && !is_paused &&
                                              !QtCommon::system->IsShuttingDown());
'@
$text = Swap-Text $text @'
    if (state_toast != nullptr) {
        state_toast->hide();
    }

    // Closing Lichii itself (e.g. Alt+F4) leaves from fullscreen; only Stop returns to the list.
'@ @'
    if (state_toast != nullptr) {
        state_toast->hide();
    }
    ui->action_Capture_Screenshot->setEnabled(false);

    // Closing Lichii itself (e.g. Alt+F4) leaves from fullscreen; only Stop returns to the list.
'@
$text = Swap-Text $text @'
    if (QtCommon::emu_thread == nullptr || !QtCommon::emu_thread->IsRunning() || stop_requested ||
        !QtCommon::system->IsPoweredOn())
        return;
'@ @'
    if (QtCommon::emu_thread == nullptr || !QtCommon::emu_thread->IsRunning() || stop_requested ||
        QtCommon::system->IsShuttingDown() || !QtCommon::system->IsPoweredOn())
        return;
'@
# Our own: no scan and no game start while files are installed to the NAND.
$text = Swap-Text $text @'
    ui->action_Install_File_NAND->setEnabled(false);

'@ @'
    ui->action_Install_File_NAND->setEnabled(false);
    // The install changes the lists of installed titles, which the scan reads without a lock. A
    // scan asked for meanwhile, also the one at the end of this function, starts when it returns.
    game_list->HoldScan(true);
    SCOPE_EXIT {
        game_list->HoldScan(false);
    };

'@
$text = Swap-Text $text @'
    if (shutdown_game_in_progress) {
        return;
    }

    disconnect(library_launch_connection);
'@ @'
    if (shutdown_game_in_progress) {
        return;
    }
    if (game_list->IsScanHeld()) {
        LOG_WARNING(Frontend, "No game starts while files are installed to the NAND");
        return;
    }

    disconnect(library_launch_connection);
'@
Save-Source $path $text

# ---- 21. Upstream file system fixes: #4410, #4404, #4364, #4446, #4336.
# ---- v8.101 files: upstream commits for packages, the library scan and saves
# #4410: an NCA inside a package that no loader recognises is an error, not a crash on its missing folder.
Use-Upstream '365d55e83e2e89969337360668505ccbc576e5f8' '59d29e129eef87d56b2dd8b3189da05cf5585e14c14c1d177efab23151750641'

# #4404: a NUP package that records only its ExeFS gets the romfs folder beside it.
Use-Upstream 'a198217b05a9465e3a377ed304b46ca83d8402df' '2065b5f2bf12cbd79630495d7a42aba3b42a5b67c9386fcc0d5ff9258f9bfc94'

# #4364: the game list marks only the update that the game starts with as active (scan cache version 6 to 7).
Use-Upstream '83669552fcbba2d371661be94cabbf91e97c073f' 'cc01345976980cb08f6ef0e37642807e025308d65102f1287fd995d31d48f1d0'

# #4446: CreateSaveDataFileSystem reads the identity of the save before its sizes. The .cpp by hand: no RequireController here.
Use-Upstream '2b1f4d09d7247bcdce4a8ee5dc255eb0ca512cb1' 'a43a3f40173e7e01f99e246998e0ea8053128389df35cc1288d68bf44f968f56' -Only @('src/core/*') -Skip @('src/core/hle/service/filesystem/fsp/fsp_srv.cpp')
$path = 'core/hle/service/filesystem/fsp/fsp_srv.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
Result FSP_SRV::CreateSaveDataFileSystem(FileSys::SaveDataCreationInfo save_create_struct,
                                         FileSys::SaveDataAttribute save_struct, u128 uid) {
    LOG_DEBUG(Service_FS, "called save_struct = {}, uid = {:016X}{:016X}", save_struct.DebugInfo(),
              uid[1], uid[0]);

    FileSys::VirtualDir save_data_dir{};
    R_RETURN(save_data_controller->CreateSaveData(&save_data_dir, FileSys::SaveDataSpaceId::User,
                                                  save_struct));
'@ @'
// A SaveDataMetaInfo follows, for the thumbnail file, which we don't create.
Result FSP_SRV::CreateSaveDataFileSystem(FileSys::SaveDataAttribute save_struct,
                                         FileSys::SaveDataCreationInfo save_create_struct) {
    LOG_DEBUG(Service_FS, "called save_struct = {}, space_id = {}", save_struct.DebugInfo(),
              save_create_struct.space_id);

    FileSys::VirtualDir save_data_dir{};
    R_RETURN(save_data_controller->CreateSaveData(&save_data_dir, save_create_struct.space_id,
                                                  save_struct));
'@
Save-Source $path $text

# #4336: game shortcuts use the library's custom artwork, keep transparency and get no empty icon path.
# First the one line an earlier upstream commit changed, so that every hunk of this one fits.
$path = 'qt_common/util/game.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
        icon_image_file = control.second->ReadAllBytes();
'@ @'
        // A package's icon entry can claim far more than its NCA holds.
        icon_image_file = FileSys::ReadDeliveredBytes(*control.second, control.second->GetSize());
'@
Save-Source $path $text
Use-Upstream '79a110dad27851cb37bb080aacc5cf9f0a2ae23c' 'f88790a2dab1b35fcfc4b7e7a83727d1c48d74b194a268896e04e2d09bdafb99'

# ---- 22. Upstream graphics and memory fixes: #4422, #4413, #4385.
# ---- v8.101 gfxmem: upstream #4422 and #4385 (#4413 is left out: it also needs a line in video_core/gpu_trace/state.cpp)

# #4422: a composite that throws stops the game cleanly, and a dropped sync request keeps its waiter until its action ends.
# Hunk 4 of due_composites.h (the loop of Run and the new Fail) is placed by hand: our class has Drop() between them.
Use-Upstream 'e0e054b748dc1587f53f993323db1ca2ebda7e58' 'd209e45a474e2c0a4259ecc970302ce90d14f2199291bd982b2329ebde413a21' -Only @('src/video_core/due_composites.h', 'src/video_core/gpu.cpp') -Skip @('src/video_core/due_composites.h#4')
$path = 'video_core/due_composites.h'
$text = Read-Source $path
$text = Swap-Text $text @'
        while (!due.empty()) {
            const Present present = std::move(due.front());
            due.pop_front();
            lk.unlock();
            composite(present.layers);
            if (present.done) {
                present.done();
            }
            lk.lock();
        }
'@ @'
        while (!failed && !due.empty()) {
            const Present present = std::move(due.front());
            due.pop_front();
            lk.unlock();
            try {
                composite(present.layers);
                if (present.done) {
                    present.done();
                }
            } catch (const std::exception& e) {
                Fail(e.what());
                return;
            } catch (...) {
                Fail("unknown exception");
                return;
            }
            lk.lock();
        }
'@
$text = Swap-Text $text @'
private:
    struct Present {
'@ @'
private:
    /// Called without `mutex` held: the failure handler stops emulation and may take locks.
    void Fail(std::string_view reason) {
        {
            std::scoped_lock lk{mutex};
            failed = true;
        }
        if (on_failure) {
            on_failure(reason);
        }
    }

    struct Present {
'@
Save-Source $path $text

# #4385: SparseLargeVector refuses the entry after its last, and a block access commits exactly the pages it covers.
# Hunk 5 of sparse_large_vector.h (IsCommittedPage) is placed by hand: the function is public in ours.
Use-Upstream '0f83d1b618d90301339c29a3ff50c4d495a55722' '247542fa08b3fa4c611b4da5105b37480e450906b54489697744afbd4c6802e5' -Only @('src/common/sparse_large_vector.h', 'src/core/memory.cpp') -Skip @('src/common/sparse_large_vector.h#5')
$path = 'common/sparse_large_vector.h'
$text = Read-Source $path
$text = Swap-Text $text @'
    [[nodiscard]] constexpr bool IsCommittedPage(std::size_t index) const noexcept {
        if (index > alloc_size / sizeof(T)) {
'@ @'
    [[nodiscard]] constexpr bool IsCommittedPage(std::size_t index) const noexcept {
        if (index >= size()) {
'@
Save-Source $path $text

# ---- 23. Upstream CPU translator: #4439, #4440 and the floating-point fast paths of #4435.
# ---- v8.101 jit: upstream #4435 (only the FP fast paths and the SVC / memory-check glue), #4439, #4440.
# NOT taken from #4435: the JIT state pointer moved by 128 bytes with halt_reason / cpsr_nzcv reordered
# (every JIT_STATE line), the Read128 / WriteCore / Write128Core callbacks, the IR inlining.
# r15 stays the plain state pointer here, so every state access below is written code.ABI_JIT_PTR + offset.

# #4322 (not taken) gave upstream this helper; the new FP paths call it. Its flag is never set in our
# tree, so the cold paths stay behind their block, where the code they replace had them.
$path = 'dynarmic/src/dynarmic/backend/x64/block_of_code.h'
$text = Read-Source $path
$text = Swap-Text $text @'
    /// A64 elide_redundant_zext.
    bool elide_redundant_zext = false;
'@ @'
    /// A64 elide_redundant_zext.
    bool elide_redundant_zext = false;

    /// A64 fp_codegen. Upstream sets it from its configuration; nothing sets it in this tree.
    bool fp_codegen = false;
'@
Save-Source $path $text

$path = 'dynarmic/src/dynarmic/backend/x64/emit_x64.h'
$text = Read-Source $path
$text = Swap-Text $text @'
bool IsZeroExtendedU32Producer(IR::Inst* inst) noexcept;

class EmitX64 {
'@ @'
bool IsZeroExtendedU32Producer(IR::Inst* inst) noexcept;

inline std::vector<DeferredEmit>& ColdDeferredEmits(BlockOfCode& code, EmitContext& ctx) {
    return code.fp_codegen && code.HasFarCode() ? ctx.far_deferred_emits : ctx.deferred_emits;
}

class EmitX64 {
'@
Save-Source $path $text

# #4435 part B: scalar FRECPE and FRSQRTE from a table (emit_x64_floating_point.cpp #5, #10), vector
# FRECPE, FRINTA ties-away and FRSQRTE (emit_x64_vector_floating_point.cpp #7 to #10).
# Scalar FRINTA ties-away (emit_x64_floating_point.cpp #9) is left out: it reserves two scratch
# registers inside FPTwoOp, after the NaN branch (the defect our Z1-1 fixed elsewhere).
# #4435 part C: x0-x7 of a system call in one copy, CheckMemoryAccess inline.
# Every other hunk of these files is the moved state pointer or the memory callbacks.
Use-Upstream 'f0693fe1f40c199934515bd6ee21922582fa1975' '2632ec11c760663f3eff62a38588819d07d0af693ef20e2cd9065390545fec4c' -Only @(
    'src/core/arm/dynarmic/arm_dynarmic_64.cpp',
    'src/core/arm/dynarmic/arm_dynarmic_64.h',
    'src/dynarmic/src/dynarmic/backend/arm64/a64_interface.cpp',
    'src/dynarmic/src/dynarmic/backend/loongarch64/a64_interface.cpp',
    'src/dynarmic/src/dynarmic/backend/riscv64/a64_interface.cpp',
    'src/dynarmic/src/dynarmic/backend/x64/a64_interface.cpp',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_vector_floating_point.cpp',
    'src/dynarmic/src/dynarmic/interface/A64/a64.h'
) -Skip @(
    'src/core/arm/dynarmic/arm_dynarmic_64.cpp#1',
    'src/core/arm/dynarmic/arm_dynarmic_64.cpp#2',
    'src/dynarmic/src/dynarmic/backend/x64/a64_interface.cpp#1',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp#3',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp#4',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp#6',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp#7',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp#8',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp#9',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp#11',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp#12',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp#13',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp#14',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp#15',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp#16',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp#17',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp#18',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp#19',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp#20',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_vector_floating_point.cpp#2',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_vector_floating_point.cpp#3',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_vector_floating_point.cpp#4',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_vector_floating_point.cpp#5',
    'src/dynarmic/src/dynarmic/backend/x64/emit_x64_vector_floating_point.cpp#6'
)

# The two taken scalar hunks name upstream's moved pointer in three lines (the address of fpsr_exc for
# the C++ fallback): two new ones in the cold paths, one old line that hunk #5 only renames. All three
# go back to the form the file uses everywhere else.
$path = 'dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
            code.lea(code.ABI_PARAM3,
                     code.ptr[code.JIT_STATE + code.GetJitStateInfo().offsetof_fpsr_exc]);
'@ @'
            code.lea(code.ABI_PARAM3,
                     code.ptr[code.ABI_JIT_PTR + code.GetJitStateInfo().offsetof_fpsr_exc]);
'@ 2
$text = Swap-Text $text @'
    code.lea(code.ABI_PARAM3, code.ptr[code.JIT_STATE + code.GetJitStateInfo().offsetof_fpsr_exc]);
    code.CallFunction(&FP::FPRecipEstimate<FPT>);
'@ @'
    code.lea(code.ABI_PARAM3, code.ptr[code.ABI_JIT_PTR + code.GetJitStateInfo().offsetof_fpsr_exc]);
    code.CallFunction(&FP::FPRecipEstimate<FPT>);
'@
Save-Source $path $text

# Nothing of the moved pointer may be left: such a line would address the state 128 bytes off.
foreach ($path in @('dynarmic/src/dynarmic/backend/x64/emit_x64_floating_point.cpp',
                    'dynarmic/src/dynarmic/backend/x64/emit_x64_vector_floating_point.cpp',
                    'dynarmic/src/dynarmic/backend/x64/a64_interface.cpp',
                    'dynarmic/src/dynarmic/backend/x64/emit_x64.h',
                    'dynarmic/src/dynarmic/backend/x64/block_of_code.h')) {
    if ((Read-Source $path) -cmatch 'JIT_STATE') { throw "$path names JIT_STATE, the moved state pointer that is not taken" }
}

# a64.h now uses std::span and did not include it.
$path = 'dynarmic/src/dynarmic/interface/A64/a64.h'
$text = Read-Source $path
$text = Swap-Text $text @'
#include <memory>
#include <string>
#include <vector>
'@ @'
#include <memory>
#include <span>
#include <string>
#include <vector>
'@
Save-Source $path $text

# #4439: a value can have more than 65535 uses in one long block (the two counters get 32 bits).
Use-Upstream 'd58b858c9b90665c21a5c033e5ec694f37751e66' 'f7736e1e18ed327e42173a75e4ac2aad1803978907447e038d9c27d79a4e2459' -Only @(
    'src/dynarmic/src/dynarmic/backend/x64/reg_alloc.h'
)

# #4440: half-precision FCMLA and FCADD no longer stop at an assertion. Hunk #1 is the check in
# FCMLA_vec, the first of the two equal places; once it is gone, #4 (FCADD_vec) stands once.
Use-Upstream '4531d9dde829d8b207258b6586a84f96b7fc3b51' '0fa0eef0fa1f3e4a4fbfaf39412726b6a1dfcc6ec3e8f5ae3cde1c3e58f33371' -Only @(
    'src/dynarmic/src/dynarmic/frontend/A64/translate/impl/simd_three_same_extra.cpp',
    'src/dynarmic/src/dynarmic/frontend/A64/translate/impl/simd_vector_x_indexed_element.cpp'
) -Pick @{
    'src/dynarmic/src/dynarmic/frontend/A64/translate/impl/simd_three_same_extra.cpp#1' = 1
}

# ---- 24. Upstream #4435 in parts: thread wake-ups, timing, macro state reuse.
# ---- v8.101 perf: parts of upstream #4435 that stand alone.
# NOT taken from #4435: the dirty marking of guest writes (gpu_dirty_memory_manager.h, memory.cpp/.h,
# core.cpp, device_memory_manager.*), the VI conductor / container and nx2_gsv changes, frame_stats,
# the syncpoint mirror callbacks, the gpu_trace recorder, gpu_split.*, nx2_render_follower.h,
# vk_scheduler.*, buffer_cache*, vk_graphics_pipeline*, kepler_compute, the query cache's report pool.

# #4435 core part B: Event::Set notifies the condition variable only while a thread waits on it
# (cv_waiters, counted under the mutex), WaitForFlag pauses between checks on a CPU with neither
# MONITORX nor WAITPKG, SetEnteredKernel stores only the first time (thread.cpp #1 to #5,
# thread.h #1 to #3, k_thread.h #1).
# #4435 core part C, second place: a reschedule wakes the timer thread only when it waits with an
# empty queue or the new time is inside the margin of the queue's top (core_timing.cpp #2).
# #4435 video: the front's macro JIT keeps one state and zeroes only the registers a macro can read
# before it writes them (macro_turing_jit.h #1 to #8, maxwell_3d.cpp #3, #6, #7), constant buffer
# data words take the short way in FrontWrite / FrontCallIncreasing (maxwell_3d.cpp #4, #5), a DMA
# read inside one page asks the rasterizer directly and reads into 64 words on the stack
# (macro.cpp #1, #2).
# #4435 video, small: the tracker answers a query inside one 64-page word from the word itself
# (memory_tracker_base.h #1, #3, #5), FlushRegion on the back skips the query cache when no report
# is pending (vk_rasterizer.cpp #1).
# Left out of these files: maxwell_3d.cpp #1, #2 and maxwell_3d.h (the bound constant buffer memo
# needs DeviceUncacheGeneration of the part not taken), memory_tracker_base.h #2 (inside #4407's
# IsRegionTrackedClean, which this tree does not have), memory_tracker_base.h #4 with
# word_manager.h (an engine write would clear the GPU bits of its pages: upstream pairs it with the
# write notification change not taken here), vk_rasterizer.cpp #2 to #4 (that notification change).
Use-Upstream 'f0693fe1f40c199934515bd6ee21922582fa1975' '2632ec11c760663f3eff62a38588819d07d0af693ef20e2cd9065390545fec4c' -Only @(
    'src/common/thread.cpp',
    'src/common/thread.h',
    'src/core/core_timing.cpp',
    'src/core/hle/kernel/k_thread.h',
    'src/video_core/buffer_cache/memory_tracker_base.h',
    'src/video_core/engines/maxwell_3d.cpp',
    'src/video_core/macro.cpp',
    'src/video_core/macro_turing_jit.h',
    'src/video_core/renderer_vulkan/vk_rasterizer.cpp'
) -Skip @(
    'src/core/core_timing.cpp#1',
    'src/video_core/buffer_cache/memory_tracker_base.h#2',
    'src/video_core/buffer_cache/memory_tracker_base.h#4',
    'src/video_core/engines/maxwell_3d.cpp#1',
    'src/video_core/engines/maxwell_3d.cpp#2',
    'src/video_core/renderer_vulkan/vk_rasterizer.cpp#2',
    'src/video_core/renderer_vulkan/vk_rasterizer.cpp#3',
    'src/video_core/renderer_vulkan/vk_rasterizer.cpp#4'
)

# #4435 core part C, first place (core_timing.cpp #1), by hand: this tree still erased the extra
# entries of an event while it walked the queue. Upstream's form: the handles are collected in the
# walk and erased after it, and the event's old time is no longer kept (the wake test above does
# not read it any more). No event time, clock or firing thread changes.
$path = 'core/core_timing.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
        bool updated = false;
        s64 previous_time = (std::numeric_limits<s64>::max)();
        std::optional<heap_t::handle_type> existing_handle;
        for (auto itr = event_queue.begin(); itr != event_queue.end(); ++itr) {
            if (itr->type_ptr == target_ptr) {
                if (!existing_handle) {
                    existing_handle = itr->handle;
                    previous_time = itr->time;
                } else {
                    // Rare duplicate: fall back to erasing extras below.
                    previous_time = (std::min)(previous_time, itr->time);
                }
            }
        }
        if (existing_handle) {
            // Erase any extra duplicates if more than one existed.
            for (auto itr = event_queue.begin(); itr != event_queue.end();) {
                if (itr->type_ptr == target_ptr && itr->handle != *existing_handle) {
                    const auto to_erase = itr->handle;
                    ++itr;
                    event_queue.erase(to_erase);
                } else {
                    ++itr;
                }
            }
            const s64 prev_top = event_queue.top().time;
'@ @'
        bool updated = false;
        std::optional<heap_t::handle_type> existing_handle;
        boost::container::small_vector<heap_t::handle_type, 4> duplicate_handles;
        for (auto itr = event_queue.begin(); itr != event_queue.end(); ++itr) {
            if (itr->type_ptr == target_ptr) {
                if (!existing_handle) {
                    existing_handle = itr->handle;
                } else {
                    // Collect duplicate handles before erasing: fibonacci_heap::erase
                    // consolidates the heap and invalidates in-flight iterators.
                    duplicate_handles.push_back(itr->handle);
                }
            }
        }
        if (existing_handle) {
            // Erase any extra duplicates if more than one existed.
            for (const auto& duplicate_handle : duplicate_handles) {
                event_queue.erase(duplicate_handle);
            }
            const s64 prev_top = event_queue.top().time;
'@
Save-Source $path $text

# ---- 25. The library search also looks through the user's own search names.
# ---- v8.126: the library search also looks through the user's own search names (user/names/search.txt)
$path = 'lichii/game/common.h'
$text = Read-Source $path
$text = Swap-Text $text @'
inline bool FilterMatches(const QString& filter, const QStandardItem* item) {
'@ @'
/// The user's other names for a game, in lower case, one per line: names in another language and
/// short forms, for the search only. They come from names/search.txt in the user folder.
QString SearchNames(quint64 program_id);

inline bool FilterMatches(const QString& filter, const QStandardItem* item) {
'@
$text = Swap-Text $text @'
    const QString file_name = sluggify(file_part) + QLatin1Char{' '} + file_title;
    return (ContainsAllWords(file_name, norm_filter) ||
            ContainsAllWords(file_title, norm_filter)) ||
'@ @'
    const QString search_names = sluggify(SearchNames(program_id));
    const QString file_name = sluggify(file_part) + QLatin1Char{' '} + file_title +
                              QLatin1Char{' '} + search_names;
    // Spaces are a matter of taste in Korean: a name is also found when they are written differently.
    const auto without_spaces = [](QString s) { return s.remove(QLatin1Char{' '}); };
    const QString joined_filter = without_spaces(norm_filter);
    const auto contains_joined = [&](const QString& names) {
        return !joined_filter.isEmpty() && without_spaces(names).contains(joined_filter);
    };
    return (ContainsAllWords(file_name, norm_filter) ||
            ContainsAllWords(file_title, norm_filter)) ||
           contains_joined(file_title) || contains_joined(search_names) ||
'@
Save-Source $path $text

$path = 'lichii/game/game_list.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
#include <QApplication>
#include <QDir>
#include <QFileInfo>
'@ @'
#include <QApplication>
#include <QDateTime>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
'@
$text = Swap-Text $text @'
#include <QHeaderView>
'@ @'
#include <QHash>
#include <QHeaderView>
'@
$text = Swap-Text $text @'
#include "common/fs/fs_util.h"
'@ @'
#include "common/fs/fs_util.h"
#include "common/fs/path_util.h"
'@
$text = Swap-Text $text @'
class GameListViewModel final : public QSortFilterProxyModel {
'@ @'
// One game per line: its title ID, "=", and its names with "|" between them. "#" starts a comment.
// Only the library uses this, on the interface's thread. A changed file is read again.
QString Lichii::SearchNames(quint64 program_id) {
    static QHash<quint64, QString> names;
    static QDateTime read_time;
    static QElapsedTimer checked;
    if (!checked.isValid() || checked.elapsed() > 2000) {
        checked.start();
        const auto path =
            Common::FS::GetEdenPath(Common::FS::EdenPath::EdenDir) / "names" / "search.txt";
        QFile file(QString::fromStdString(Common::FS::PathToUTF8String(path)));
        const QDateTime modified = QFileInfo(file).lastModified();
        constexpr qint64 MaxBytes = 1024 * 1024;
        if (!modified.isValid()) {
            names.clear();
            read_time = {};
        } else if (modified != read_time && file.size() <= MaxBytes &&
                   file.open(QIODevice::ReadOnly)) {
            names.clear();
            read_time = modified;
            QString text = QString::fromUtf8(file.read(MaxBytes));
            text.remove(QChar{u'\uFEFF'}).remove(QLatin1Char{'\r'});
            for (const QString& line : text.split(QLatin1Char{'\n'}, Qt::SkipEmptyParts)) {
                const qsizetype equals = line.indexOf(QLatin1Char{'='});
                bool is_id = false;
                const quint64 id = equals == 16 ? line.left(16).toULongLong(&is_id, 16) : 0;
                if (is_id && id != 0) {
                    names.insert(id, line.mid(equals + 1)
                                         .toLower()
                                         .replace(QLatin1Char{'|'}, QLatin1Char{'\n'}));
                }
            }
            LOG_INFO(Frontend, "Search names read for {} games", names.size());
        }
    }
    return names.value(program_id);
}

class GameListViewModel final : public QSortFilterProxyModel {
'@
Save-Source $path $text

# ---- 26. A save state pairs the GPU channels by their order, so a state also loads at a title screen that makes them again.
# ---- v8.127: a save state pairs the GPU channels by their order, not by their number
$path = 'core/hle/service/nvdrv/devices/nvhost_gpu.h'
$text = Read-Source $path
$text = Swap-Text $text @'
    Kernel::KEvent* QueryEvent(u32 event_id) override;

private:
    friend class nvhost_as_gpu;
'@ @'
    Kernel::KEvent* QueryEvent(u32 event_id) override;

    /// What a save state keeps of an open channel: its descriptor, syncpoint and session, whether
    /// it is ready, and what the game set on it. Only at a stop point.
    using AtStop = std::array<u64, 8>;
    AtStop ChannelAtStop(DeviceFD fd) const;
    /// Gives the channel the descriptor, the syncpoint and the settings of a saved one.
    void SetChannelForLoad(const AtStop& saved);

private:
    friend class nvhost_as_gpu;
'@
$text = Swap-Text $text @'
#include <map>
#include <memory>
#include <vector>
#include "common/bit_field.h"
'@ @'
#include <array>
#include <map>
#include <memory>
#include <vector>
#include "common/bit_field.h"
'@
Save-Source $path $text

$path = 'core/hle/service/nvdrv/devices/nvhost_gpu.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
void nvhost_gpu::OnClose(DeviceFD fd) {
    sessions.erase(fd);
}
'@ @'
void nvhost_gpu::OnClose(DeviceFD fd) {
    sessions.erase(fd);
}

nvhost_gpu::AtStop nvhost_gpu::ChannelAtStop(DeviceFD fd) const {
    const auto session = sessions.find(fd);
    return {static_cast<u64>(fd),
            channel_syncpoint,
            session != sessions.end() ? static_cast<u64>(session->second.id) : ~u64{0},
            channel_state->initialized ? 1ULL : 0ULL,
            static_cast<u32>(static_cast<s32>(nvmap_fd)),
            static_cast<u64>(user_data),
            static_cast<u32>(channel_priority),
            static_cast<u32>(channel_timeslice)};
}

void nvhost_gpu::SetChannelForLoad(const AtStop& saved) {
    // The load checked that the session is this channel's own (Module::CanSetGpuChannels).
    sessions.clear();
    sessions[static_cast<DeviceFD>(saved[0])] = NvCore::SessionId{static_cast<size_t>(saved[2])};
    channel_syncpoint = static_cast<u32>(saved[1]);
    nvmap_fd = static_cast<s32>(static_cast<u32>(saved[4]));
    user_data = saved[5];
    channel_priority = static_cast<u32>(saved[6]);
    channel_timeslice = static_cast<u32>(saved[7]);
}
'@
Save-Source $path $text

$path = 'core/hle/service/nvdrv/nvdrv.h'
$text = Read-Source $path
$text = Swap-Text $text @'
    void SetVideoChannels(const VideoChannels& saved);
'@ @'
    void SetVideoChannels(const VideoChannels& saved);

    /// The open GPU channels (nvhost_gpu::ChannelAtStop) in the order of their descriptors.
    using GpuChannels = std::vector<std::array<u64, 8>>;
    GpuChannels GpuChannelsNow() const;
    bool CanSetGpuChannels(const GpuChannels& saved) const;
    void SetGpuChannels(const GpuChannels& saved);
'@
Save-Source $path $text

$path = 'core/hle/service/nvdrv/nvdrv.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
void Module::CaptureHostState(Core::SaveState::HostCapture& capture) {
'@ @'
namespace {
constexpr std::string_view GpuChannelName{"/dev/nvhost-gpu"};
} // namespace

Module::GpuChannels Module::GpuChannelsNow() const {
    GpuChannels now;
    for (const auto& [fd, device] : open_files) {
        if (device->DeviceName() == GpuChannelName) {
            now.push_back(std::static_pointer_cast<Devices::nvhost_gpu>(device)->ChannelAtStop(fd));
        }
    }
    std::ranges::sort(now);
    return now;
}

bool Module::CanSetGpuChannels(const GpuChannels& saved) const {
    const GpuChannels now = GpuChannelsNow();
    if (saved == now) {
        return true;
    }
    // A game that makes its channels again on the way from its title screen gets new descriptors
    // and numbers for them. As many channels in the same order do the same work, so this
    // machine's channels take the descriptors of the save. Switch 2 drivers keep more by the
    // channel: there the descriptors must be the same.
    if (saved.size() != now.size()) {
        return false;
    }
    u64 last_fd = 0;
    std::vector<u64> syncpoints;
    for (size_t i = 0; i < saved.size(); ++i) {
        const auto& channel = saved[i];
        const u64 fd = channel[0], syncpoint = channel[1];
        if (fd <= last_fd || fd > 0x7fffffff || syncpoint == 0 || syncpoint >= MaxSyncPoints ||
            channel[2] != now[i][2] || channel[3] != now[i][3] ||
            (Devices::g_nx2_driver && fd != now[i][0])) {
            return false;
        }
        last_fd = fd;
        if (std::ranges::find(syncpoints, syncpoint) != syncpoints.end()) {
            return false;
        }
        syncpoints.push_back(syncpoint);
        // A video channel of this machine at the place is closed before (SetVideoChannels).
        const auto it = open_files.find(static_cast<DeviceFD>(fd));
        if (it != open_files.end() && it->second->DeviceName() != GpuChannelName &&
            std::ranges::find(VideoChannelNames, it->second->DeviceName()) ==
                VideoChannelNames.end()) {
            return false;
        }
    }
    return true;
}

void Module::SetGpuChannels(const GpuChannels& saved) {
    const GpuChannels now = GpuChannelsNow();
    if (saved == now) {
        return;
    }
    std::vector<std::shared_ptr<Devices::nvdevice>> devices;
    for (const auto& channel : now) {
        const auto it = open_files.find(static_cast<DeviceFD>(channel[0]));
        devices.push_back(it->second);
        open_files.erase(it);
    }
    for (size_t i = 0; i < saved.size(); ++i) {
        const auto fd = static_cast<DeviceFD>(saved[i][0]);
        std::static_pointer_cast<Devices::nvhost_gpu>(devices[i])->SetChannelForLoad(saved[i]);
        open_files.insert_or_assign(fd, devices[i]);
        LOG_INFO(Service_NVDRV, "Save state load: GPU channel fd {} is fd {} (syncpoint {} -> {})",
                 now[i][0], fd, now[i][1], saved[i][1]);
    }
}

void Module::CaptureHostState(Core::SaveState::HostCapture& capture) {
'@
$text = Swap-Text $text @'
                          "NV video channels");
    std::map<DeviceFD, std::vector<u8>> files;
'@ @'
                          "NV video channels");
    // Also before the syncpoint counters, which hold what is reserved in the save.
    capture.PreparedState([this] { return GpuChannelsNow(); },
                          [this](GpuChannels&& wanted) -> std::function<void()> {
                              if (!CanSetGpuChannels(wanted)) {
                                  return {};
                              }
                              return [this, saved = std::move(wanted)] { SetGpuChannels(saved); };
                          },
                          "NV GPU channels");
    std::map<DeviceFD, std::vector<u8>> files;
'@
$text = Swap-Text $text @'
        if (std::ranges::find(VideoChannelNames, name) != VideoChannelNames.end()) {
            continue;
        }
        files.emplace(fd, std::vector<u8>(name.begin(), name.end()));
'@ @'
        if (name == GpuChannelName ||
            std::ranges::find(VideoChannelNames, name) != VideoChannelNames.end()) {
            continue;
        }
        files.emplace(fd, std::vector<u8>(name.begin(), name.end()));
'@
Save-Source $path $text

$path = 'core/savestate/kernel_image.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
/// The events of a heap that the host objects of a state list name: a pointer list or a raw
'@ @'
/// The place and the length of the number of a GPU channel in the role of one of its events
/// ("...:GpuChannel6:ErrorNotifier#0", nvhost_gpu), or a length of 0.
std::pair<size_t, size_t> GpuChannelNumber(std::string_view role) {
    constexpr std::string_view mark{":GpuChannel"};
    const size_t found = role.find(mark);
    if (found == std::string_view::npos) {
        return {0, 0};
    }
    const size_t start = found + mark.size();
    const size_t end = role.find_first_not_of("0123456789", start);
    if (end == std::string_view::npos || role[end] != ':' || end - start > 9) {
        return {0, 0};
    }
    return {start, end - start};
}

/// Gives the events of the file's GPU channels the numbers of this machine's channels, in
/// order. A game that makes its channels again on the way from its title screen has the same
/// ones with higher numbers. With another count of channels the roles stay as they are, and the
/// load is refused for them.
void PairGpuChannels(Roles& file_roles, const Roles& own_roles) {
    const auto numbers = [](const Roles& roles) {
        std::set<u32> out;
        if (const auto events = roles.find("KEvent"); events != roles.end()) {
            for (const auto& [slot, role] : events->second) {
                if (const auto [at, size] = GpuChannelNumber(role); size != 0) {
                    out.insert(static_cast<u32>(std::stoul(role.substr(at, size))));
                }
            }
        }
        return out;
    };
    const std::set<u32> file = numbers(file_roles), own = numbers(own_roles);
    if (file == own || file.size() != own.size()) {
        return;
    }
    std::map<u32, u32> own_number;
    for (auto from = file.begin(), to = own.begin(); from != file.end(); ++from, ++to) {
        own_number.emplace(*from, *to);
    }
    for (auto& [slot, role] : file_roles.at("KEvent")) {
        if (const auto [at, size] = GpuChannelNumber(role); size != 0) {
            const auto number = static_cast<u32>(std::stoul(role.substr(at, size)));
            role.replace(at, size, fmt::format("{}", own_number.at(number)));
        }
    }
}

/// The events of a heap that the host objects of a state list name: a pointer list or a raw
'@
$text = Swap-Text $text @'
    const Roles own_roles = ObjectRoles(system, scan);
    for (const SavedHeap& heap : heaps) {
'@ @'
    const Roles own_roles = ObjectRoles(system, scan);
    PairGpuChannels(file_roles, own_roles);
    for (const SavedHeap& heap : heaps) {
'@
Save-Source $path $text

$path = 'video_core/savestate/gpu_state.cpp'
$text = Read-Source $path
$text = Swap-Text $text @'
struct GpuSnapshot {
    std::vector<Record> states;
'@ @'
struct GpuSnapshot {
    /// This machine's channel for each channel of the file: as many, in the same order. The
    /// records and `prepared` have the file's numbers.
    std::map<s32, s32> own_channels;
    std::vector<Record> states;
'@
$text = Swap-Text $text @'
    // Read in CaptureChannel and CaptureGlobals order. Every record must occur exactly once.
    const auto read_state = [&](StateKind kind, Tegra::Control::ChannelState* channel = nullptr) {
'@ @'
    // The file's number of the channel in work. The numbers rise from channel to channel.
    s32 file_channel = -1;
    // Read in CaptureChannel and CaptureGlobals order. Every record must occur exactly once.
    const auto read_state = [&](StateKind kind, Tegra::Control::ChannelState* channel = nullptr) {
'@
$text = Swap-Text $text @'
            header.channel != (channel ? channel->bind_id : -1)) {
'@ @'
            header.channel != (channel ? file_channel : -1)) {
'@
$text = Swap-Text $text @'
        if (saved.bind_id != channel->bind_id ||
            saved.address_space != AddressSpaceId(system, *channel->memory_manager)) {
            return "the GPU channels or their address spaces are not those of the save";
        }
'@ @'
        if (saved.bind_id <= file_channel ||
            saved.address_space != AddressSpaceId(system, *channel->memory_manager)) {
            return "the GPU channels or their address spaces are not those of the save";
        }
        file_channel = saved.bind_id;
        snapshot->own_channels.emplace(file_channel, channel->bind_id);
'@
$text = Swap-Text $text @'
        const auto it = channels.find(header.channel);
        auto* const channel = it != channels.end() ? it->second : nullptr;
'@ @'
        const auto own = snapshot.own_channels.find(header.channel);
        const auto it = own != snapshot.own_channels.end() ? channels.find(own->second)
                                                           : channels.end();
        auto* const channel = it != channels.end() ? it->second : nullptr;
'@
Save-Source $path $text

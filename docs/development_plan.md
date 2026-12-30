# Ultimate Street Racing -- Mobile Game Development Plan

> The first plan, kept for reference. The current one is [shiftline_plan.md](shiftline_plan.md).

> Note: the project uses Godot 4.8 instead of Unreal Engine 5. The rest of the plan still applies.

## 1. Project Vision

Build a premium-quality open-world 3D racing game for Android and iOS,
inspired by the visual quality and racing experience of games such as
Racing Master.

**Working title:** Ultimate Street Racing

### Core experience

-   Explore a detailed 3D city, highways, tunnels, bridges and mountain
    roads.
-   Drive a collection of realistic sports cars and supercars.
-   Participate in street races, circuit races, time trials and drift
    challenges.
-   Customize vehicle appearance and performance.
-   Experience changing weather, wet roads and day/night cycles.
-   Compete against AI opponents first, with online multiplayer planned
    for a later phase.

**Target platforms:** Android and iOS\
**Visual target:** Premium, console-inspired graphics optimized for
mobile devices.

------------------------------------------------------------------------

## 2. Recommended Technology Stack

  -----------------------------------------------------------------------
  Area                    Technology              Responsibility
  ----------------------- ----------------------- -----------------------
  Mobile application      Flutter                 Login, home, garage,
                                                  profile, store and
                                                  navigation

  3D game                 Unreal Engine 5         Rendering, vehicle
                                                  physics, maps, AI,
                                                  cameras and gameplay

  Backend platform        Supabase                Managed cloud backend

  Database                Supabase PostgreSQL     Player profiles, cars,
                                                  upgrades, progress and
                                                  race records

  Authentication          Supabase Auth           Registration, login and
                                                  session management

  Server-side logic       Supabase Edge Functions Secure rewards,
                                                  purchases and score
                                                  submissions

  Realtime                Supabase Realtime       Lobby updates and
                                                  player presence

  File storage            Supabase Storage        Player images and
                                                  configuration assets

  Notifications           Firebase Cloud          Push notifications, if
                          Messaging               required
  -----------------------------------------------------------------------

### Hosting approach

-   Do not create or maintain a self-hosted backend server or VPS.
-   Use Supabase managed services for application data and backend
    operations.
-   Keep secrets and service-role credentials out of Flutter and Unreal
    client builds.
-   Review Supabase quotas, pricing, storage and function limits before
    production launch.

### Important architecture decision

Flutter is not a high-end 3D game engine. Unreal Engine should own the
3D racing experience, while Flutter should own the surrounding mobile
application experience.

Treat Flutter and Unreal as integrated application layers, not as two
independent games. Validate the native integration on both Android and
iOS before committing to the full architecture.

Possible approaches: 1. Flutter shell with Unreal embedded gameplay. 2.
Unreal standalone game with a Flutter companion application.

The first option better matches the requested Flutter-led app
experience, but embedding Unreal in Flutter requires a technical proof
of concept and careful lifecycle, memory and build integration work.

------------------------------------------------------------------------

## 3. High-Level Architecture

``` text
                Android / iOS Application
                           |
              +------------+------------+
              |                         |
         Flutter Layer             Unreal Layer
       App experience              3D gameplay
              |                         |
       Login / Profile             Vehicle physics
       Garage / Store              Maps / Environment
       Leaderboards                Camera / Controls
       Navigation                  AI / Race gameplay
              |                         |
              +------------+------------+
                           |
                    Supabase Cloud
                           |
       +-------------------+-------------------+
       |                   |                   |
   Auth Service        PostgreSQL          Storage
       |                   |                   |
   User sessions      Player data        Images/assets
                           |
                  Supabase Edge Functions
                           |
              Secure game operations
```

### Responsibility split

**Flutter** - Splash and onboarding. - Login and registration. - Home
dashboard. - Garage and car selection UI. - Car details and
customization screens. - Player profile and statistics. - Leaderboards
and race history. - Store and settings.

**Unreal Engine** - 3D rendering and environments. - Vehicle movement
and physics. - Driving controls and camera systems. - AI opponents and
traffic. - Race countdown, checkpoints and finish logic. - Collision and
vehicle effects. - In-game HUD and pause interface.

**Supabase** - Authentication and player identity. - Player profiles and
progression. - Car ownership and inventory. - Cloud saves and race
history. - Leaderboard data. - Secure rewards and purchase operations. -
Lobby metadata and player presence.

------------------------------------------------------------------------

## 4. Game Features and Modules

### A. Garage and Car Collection

-   3D vehicle showroom.
-   Car catalogue and vehicle previews.
-   Buy, unlock and select cars.
-   Vehicle specifications and performance ratings.
-   Save selected vehicle to the player's profile.

### B. Car Customization

-   Paint colors and vinyl wraps.
-   Wheels, spoilers and body kits.
-   Engine, turbo, brakes and suspension upgrades.
-   Performance comparison before and after upgrades.
-   Persist customization and upgrade data.

### C. Open-World Environment

-   Modern city environment.
-   Highways, tunnels, bridges and mountain roads.
-   Traffic vehicles and optional pedestrians.
-   Day/night cycle.
-   Weather conditions such as rain, fog and clear skies.
-   Mobile-friendly level streaming and environment optimization.

### D. Driving System

-   Steering, acceleration and braking.
-   Drift and handbrake.
-   Vehicle suspension and handling.
-   First-person cockpit and third-person camera.
-   Collision and damage effects.
-   Optional touch, tilt and controller input.

### E. Racing Missions

-   Circuit racing.
-   Street racing.
-   Time trials.
-   Drift challenges.
-   Police chase missions.
-   AI opponents with different difficulty levels.
-   Race rewards and progression.

### F. Multiplayer and Competition

-   Player profiles and friends.
-   Online leaderboards.
-   Race rooms and invitations.
-   Matchmaking.
-   Real-time multiplayer races in a later phase.

------------------------------------------------------------------------

## 5. Flutter Application Screens

  Screen             Main functionality
  ------------------ ------------------------------------
  Splash             Branding and initialization
  Login / Register   Supabase authentication
  Home               Player dashboard and navigation
  Garage             Car collection and selection
  Car Details        Specifications and upgrades
  Customization      Paint, wheels and modifications
  Game Mode          Select race type
  Race History       Previous race results
  Leaderboard        Global rankings
  Profile            Player statistics and achievements
  Shop               Cars, upgrades and items
  Settings           Graphics, sound and controls

The actual racing scene, driving controls, 3D camera and in-game HUD
should be rendered by Unreal Engine.

------------------------------------------------------------------------

## 6. Supabase Database Design

Suggested initial tables:

  Table                 Purpose
  --------------------- ------------------------------------
  profiles              Player information
  player_stats          Level, XP and statistics
  cars                  Master car catalogue
  player_cars           Cars owned by players
  car_upgrades          Available upgrades
  player_upgrades       Purchased upgrades
  player_inventory      Items and rewards
  currencies            Coin and premium currency balances
  races                 Race definitions and metadata
  race_results          Player race results
  achievements          Achievement definitions
  player_achievements   Unlocked achievements
  friends               Friend relationships
  race_lobbies          Lobby and matchmaking metadata

### Security requirements

-   Enable Row Level Security (RLS) on tables containing player-owned
    data.
-   Players must only read or modify records they are authorized to
    access.
-   Use Edge Functions for sensitive operations such as rewards,
    purchases and score submissions.
-   Never expose the Supabase service-role key in Flutter or Unreal
    client builds.
-   Validate submitted race results; do not blindly trust
    client-submitted scores or rewards.
-   Add database constraints and transaction-safe operations for
    currency and inventory changes.
-   Apply rate limits and abuse monitoring to sensitive functions.

### Suggested initial data relationships

-   `profiles.id` references the authenticated user.
-   `player_stats.player_id` references `profiles.id`.
-   `player_cars.player_id` references `profiles.id`.
-   `player_cars.car_id` references `cars.id`.
-   `player_upgrades.player_car_id` references `player_cars.id`.
-   `race_results.player_id` references `profiles.id`.
-   `race_results.race_id` references `races.id`.

Create migrations for schema changes and keep seed data separate from
production player data.

------------------------------------------------------------------------

## 7. Development Roadmap

The following estimates are preliminary planning ranges for a small,
experienced team. Actual timing depends on team size, asset quality,
native integration complexity and testing scope. Phases may overlap.

### Phase 1 -- Technical Foundation

**Estimated duration: 1--2 weeks**

Tasks: - Create the Flutter project. - Create the Unreal Engine mobile
project. - Create the Supabase project. - Test Flutter and Unreal native
integration. - Test Android and iOS builds. - Validate graphics and
performance on physical devices. - Define communication between Flutter
and Unreal.

Deliverable: A working mobile application that can launch a playable 3D
scene.

### Phase 2 -- Vehicle Prototype

**Estimated duration: 2--3 weeks**

Tasks: - Import the first sports car. - Implement vehicle physics and
handling. - Add steering, acceleration and braking. - Add camera
systems. - Implement drifting and handbrake. - Tune controls for
touchscreens.

Deliverable: One fully controllable 3D car.

### Phase 3 -- Environment Development

**Estimated duration: 3--5 weeks**

Tasks: - Create the first city map. - Add roads, buildings and
traffic. - Add lighting and weather. - Implement a day/night cycle. -
Optimize environments for mobile. - Add checkpoints and a basic test
route.

Deliverable: A playable first open-world map.

### Phase 4 -- Garage and Customization

**Estimated duration: 2--3 weeks**

Tasks: - Build the car showroom. - Implement vehicle selection. - Add
paint and visual customization. - Add engine and performance upgrades. -
Connect garage data with Supabase. - Persist the selected car and its
configuration.

Deliverable: A functional player garage.

### Phase 5 -- Racing Missions

**Estimated duration: 3--4 weeks**

Tasks: - Add race tracks and checkpoints. - Implement AI competitors. -
Add race countdown and timers. - Implement finish and result logic. -
Add rewards and experience points. - Implement mission progression.

Deliverable: Complete offline racing gameplay.

### Phase 6 -- Cloud Backend

**Estimated duration: 2--3 weeks**

Tasks: - Implement Supabase authentication. - Save player profiles and
cloud progress. - Manage car ownership and inventory. - Implement secure
rewards and economy operations. - Add leaderboards and race history. -
Configure RLS and Edge Functions. - Test reconnect and offline behavior.

Deliverable: A cloud-connected game.

### Phase 7 -- Online Multiplayer

**Estimated duration: 4--8+ weeks**

Tasks: - Evaluate a managed multiplayer hosting solution. - Implement
matchmaking and race rooms. - Synchronize player vehicles. - Implement
authoritative race results. - Add disconnect and reconnect handling. -
Add anti-cheat protections. - Load-test multiplayer sessions.

Deliverable: An online racing experience.

### Phase 8 -- Release and Optimization

**Estimated duration: 2--4 weeks**

Tasks: - Optimize Android and iOS builds. - Add graphics quality
settings. - Optimize memory, battery and loading times. - Add crash
monitoring and analytics. - Test on a range of physical devices. -
Prepare store listings and release builds.

Deliverable: A release-ready mobile game.

------------------------------------------------------------------------

## 8. Graphics and Performance Strategy

The goal is premium visuals while maintaining stable performance on
supported mobile devices.

### Graphics profiles

  Profile   Target
  --------- -------------------------------
  Low       Entry-level supported devices
  High      Mid-range devices
  Ultra     Flagship devices

### Planned visual features

-   High-quality car models and textures.
-   Realistic reflections and shadows where supported.
-   Dynamic lighting.
-   Motion blur and post-processing.
-   Rain and wet-road effects.
-   Day/night cycle.
-   Detailed vehicle interiors.
-   Environment effects and particles.

### Performance requirements

-   Define minimum supported device specifications.
-   Establish 30 FPS and 60 FPS performance targets by device tier.
-   Profile GPU, CPU, memory, thermal behavior and battery usage.
-   Use level streaming and appropriate asset LODs.
-   Optimize texture sizes, materials, shadows and draw calls.
-   Test on physical Android and iOS devices throughout development.

Do not assume desktop-quality rendering features will work on every
mobile device. Benchmark early and choose scalable rendering settings.

------------------------------------------------------------------------

## 9. Backend and Multiplayer Hosting Strategy

### Features suitable for Supabase

-   Authentication and profiles.
-   Car collections and upgrades.
-   Cloud saves.
-   Leaderboards and race history.
-   Lobby metadata and player presence.
-   Secure rewards and purchases through Edge Functions.

### Important multiplayer limitation

Supabase Realtime is useful for lobby updates and presence, but it
should not be treated as an authoritative, high-frequency vehicle
simulation server.

For competitive real-time racing, use a managed multiplayer hosting
service or authoritative game server provider. This avoids operating
your own VPS, but adds a separate service and cost.

### Recommended release strategy

For the first release, prioritize: - Offline racing with AI opponents. -
Cloud saves. - Asynchronous leaderboards. - Ghost racing or time-trial
comparisons.

Add live multiplayer after the driving experience and core architecture
are stable.

------------------------------------------------------------------------

## 10. Initial Repository Structure

``` text
ultimate-racing/
│
├── flutter_app/
│   ├── lib/
│   │   ├── core/
│   │   ├── auth/
│   │   ├── home/
│   │   ├── garage/
│   │   ├── customization/
│   │   ├── profile/
│   │   ├── leaderboard/
│   │   └── services/
│   └── pubspec.yaml
│
├── unreal_game/
│   ├── Config/
│   ├── Content/
│   │   ├── Vehicles/
│   │   ├── Environments/
│   │   ├── Maps/
│   │   ├── Materials/
│   │   ├── UI/
│   │   ├── Audio/
│   │   └── Blueprints/
│   └── Source/
│
└── supabase/
    ├── migrations/
    ├── functions/
    └── seed.sql
```

This is a logical starting structure. The actual Unreal project layout
and Flutter integration may require adjustments based on the selected
native embedding approach.

------------------------------------------------------------------------

## 11. First Development Milestone: Playable Prototype

Do not begin by creating many cars or a huge city. First build one
polished, playable prototype.

### Prototype acceptance criteria

1.  Flutter application opens successfully.
2.  Supabase login and registration work.
3.  User can enter the 3D racing environment.
4.  One detailed sports car is available.
5.  Car can accelerate, brake, steer and drift.
6.  Camera can switch between cockpit and third-person.
7.  One small city environment is playable.
8.  Race completion and score are saved in Supabase.
9.  Game runs on a physical Android device with stable performance.
10. iOS integration feasibility is validated before full production.

### First prototype content

-   One sports car.
-   One small city or test-road environment.
-   One driving mode.
-   Basic vehicle physics.
-   Two camera views.
-   Basic race timer and finish line.
-   Supabase authentication and race-result persistence.

------------------------------------------------------------------------

## 12. Initial Project Decisions

Recommended starting decisions:

  -----------------------------------------------------------------------
  Decision                            Recommendation
  ----------------------------------- -----------------------------------
  Application architecture            Flutter shell + Unreal gameplay,
                                      subject to integration proof of
                                      concept

  Initial map                         One detailed modern city

  Initial car collection              5 cars planned; prototype starts
                                      with 1

  Multiplayer                         Offline first, online later

  Backend                             Supabase managed services

  3D engine                           Unreal Engine 5

  Mobile platforms                    Android and iOS

  First milestone                     Playable 3D racing prototype
  -----------------------------------------------------------------------

------------------------------------------------------------------------

## 13. Immediate Action Plan

### Step 1 -- Validate the architecture

-   Install the required Flutter and Unreal development toolchains.
-   Create a minimal Flutter application.
-   Create a minimal Unreal mobile project.
-   Test the proposed native integration.
-   Verify Android and iOS build feasibility.
-   Measure memory usage and rendering performance.

### Step 2 -- Set up Supabase

-   Create development and production environments.
-   Configure authentication.
-   Create initial database migrations.
-   Add RLS policies.
-   Implement a test Edge Function.
-   Connect Flutter to Supabase.

### Step 3 -- Build the first playable car

-   Import a suitable vehicle asset.
-   Configure vehicle physics.
-   Implement mobile driving controls.
-   Add camera switching.
-   Test handling on a physical phone.

### Step 4 -- Build the first test environment

-   Create a small road and city block.
-   Add lighting and environment assets.
-   Optimize the scene for mobile.
-   Run performance tests.

### Step 5 -- Connect game progress

-   Save player identity and selected car.
-   Save race completion and results securely.
-   Reload player progress after login.
-   Test network failure and reconnection.

### Step 6 -- Review the prototype

-   Test gameplay quality.
-   Review graphics and device performance.
-   Confirm the Flutter--Unreal integration is maintainable.
-   Decide whether to proceed to the full open-world map.

------------------------------------------------------------------------

## 14. Key Risks and Mitigations

  -----------------------------------------------------------------------
  Risk                                Mitigation
  ----------------------------------- -----------------------------------
  Flutter--Unreal integration         Build a technical proof of concept
  complexity                          first

  High mobile graphics requirements   Use scalable quality profiles and
                                      device profiling

  Large open-world loading times      Use level streaming and optimized
                                      assets

  Multiplayer latency                 Use managed authoritative
                                      multiplayer infrastructure

  Score and currency manipulation     Validate sensitive operations
                                      server-side

  Supabase usage and cost growth      Monitor quotas, database
                                      performance and storage

  iOS build complexity                Validate iOS integration in Phase 1

  Asset licensing                     Use properly licensed or original
                                      game assets
  -----------------------------------------------------------------------

------------------------------------------------------------------------

## Final Recommendation

Build the game in this order:

1.  Flutter + Unreal integration proof of concept.
2.  Supabase authentication and database foundation.
3.  One realistic car with excellent driving physics.
4.  One small, detailed 3D city.
5.  Offline racing missions and AI opponents.
6.  Garage, upgrades and player progression.
7.  Cloud saves and leaderboards.
8.  Managed online multiplayer.
9.  Optimization and store release.

**The most important first milestone is not the complete open world. It
is proving that Flutter, Unreal Engine and Supabase work together
reliably on real Android and iOS devices.**

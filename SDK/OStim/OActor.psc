Scriptname OActor
{Compile-time header stub for OStim's OActor script - NOT shipped, NOT installed.

 OStim's real OActor.psc declares the excitement functions below as clean natives, but it ALSO
 contains non-native helper functions (UpdateExpression, HasSchlong, SortActors, GetSceneID)
 whose bodies reference OUtils / OSexIntegrationMain. Those in turn need RaceMenu's NiOverride
 (nioverride) and SkyUI input options (AddInputOption) that are absent from this compile
 environment, so compiling against the real OActor fails the whole build.

 This stub declares ONLY the native excitement functions OiYield actually calls, so the compiler
 can resolve them without pulling in that broken closure. It lives in SDK\OStim (ahead of the
 game's Data\Scripts\Source in the import order) purely to shadow the real file at COMPILE time.
 At runtime the game loads OStim's own OActor.pex and these calls bind to the OStim DLL natives
 exactly as normal. Signatures here are copied verbatim from OStim's OActor.psc so they match.}

float Function GetExcitement(Actor Act) Global Native
Function SetExcitement(Actor Act, float Excitement) Global Native
Function ModifyExcitement(Actor Act, float Excitement, bool RespectMultiplier = false) Global Native

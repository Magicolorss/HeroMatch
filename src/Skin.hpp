#pragma once
#include "Match.hpp"

// Original-input warm-color qualifier for scene-linear AP1. No spatial or
// temporal state. Objects sharing these chromaticities can also qualify.
namespace hm {
namespace skin_detail {
inline double ramp(double x,double a,double b) noexcept{
    const auto u=std::clamp((x-a)/(b-a),0.,1.);
    return u*u*(3.-2.*u);
}
} // namespace skin_detail

inline double skinWeight(const sm::V& v) noexcept{
    using skin_detail::ramp;
    const double r=v[0],g=v[1],b=v[2];
    // In the warm sector red is highest, blue lowest. Stop before a divide
    // on neutrals, black or an invalid channel. Smooth ramps reach zero
    // before the sector boundaries and outside the usable exposure range.
    if(!(r>g && g>b))return 0.;
    const auto& yrow=sm::xyz[1];
    const double y=yrow[0]*r+yrow[1]*g+yrow[2]*b;
    if(!(y>.00075 && y<3.5))return 0.;
    const double span=r-b;
    if(!(span>.10*y && span<1.43*y))return 0.;
    // Dimensionless hue and saturation proxies keep the key stable across
    // exposure changes. The limits are artistic heuristics, not a skin model.
    const double h=(g-b)/span;
    if(!(h>.02 && h<.58))return 0.;
    const double s=span/y;
    return ramp(h,.02,.22)*(1.-ramp(h,.42,.58)) *
           ramp(s,.10,.35)*(1.-ramp(s,1.,1.43)) *
           ramp(y,.00075,.006)*(1.-ramp(y,.95,3.5));
}

inline sm::V protectSkin(const sm::V& input,sm::V matched,double exposure,double amount) noexcept{
    const double w=amount*skinWeight(input);
    if(w>0.)for(int i=0;i<3;++i)
        matched[i]+=w*(input[i]*exposure-matched[i]);
    return matched;
}
} // namespace hm

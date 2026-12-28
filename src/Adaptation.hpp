#pragma once
#include "Native.hpp"

// Explicit alternative to the default CAT16 basis. Measurements and gains
// must always travel with their basis, including locked gains.
// Linear Bradford matrix and B^-1 diag(g) B convention: ICC Technical
// Note 02-2003, https://www.color.org/chadtag/
namespace hm {
inline constexpr M bradfordXYZ={{{.8951,.2664,-.1614},
                                {-.7502,1.7135,.0367},
                                {.0389,-.0685,1.0296}}};
inline const M bradfordAP1=compose(bradfordXYZ,xyz);
inline const M fromBradford=inverse(bradfordAP1);

inline M bradfordCorrection(V stops,double amount){
    auto weighted=bradfordAP1;
    for(int i=0;i<3;i++){
        const double factor=std::exp2(stops[i]*amount);
        for(double& v:weighted[i])v*=factor;
    }
    return compose(fromBradford,weighted);
}

// Match the normal sampling grid and central rank band, but calculate each
// channel in the requested basis *before* taking the five percentiles.
// Transforming saved CAT16 percentiles into Bradford would be incorrect.
inline Stats bradfordSample(View frame){
    return detail::sampleGrid<true>(frame,true,bradfordAP1);
}
} // namespace hm
